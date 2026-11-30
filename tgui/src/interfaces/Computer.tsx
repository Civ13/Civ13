import { type ComponentType, type ReactNode, useEffect, useRef, useState } from 'react';
import type { ComputerBoard, ComputerChat, ComputerData, ComputerFactory, ComputerFile, ComputerFiles, ComputerMail, ComputerNet } from '../data';
import type { Params, ScreenProps } from '../types';
import { list, str } from './common';

// The modular computer. One window for every machine: data.shell picks the
// look and each shell reads the same snapshot and sends the same actions.
// Only the 1969 command-line shell exists so far, with the Files program and the wired network programs; add "desktop" and "mobile"
// to the shells table below when they are built.
type UI = ScreenProps<ComputerData>;
// The server refuses an action payload over 8192 bytes; a save that would not
// fit is stopped here with a plain message instead of vanishing.
export const PAYLOAD_LIMIT = 8000;
const bytes = (value: string) => typeof TextEncoder === 'function' ? new TextEncoder().encode(value).length : unescape(encodeURIComponent(value)).length;
const on = (value: unknown) => value === true || value === 1;
const kb = (value: unknown) => `${Number(value) || 0} KB`;

// A command on the screen: a server action when it has one, otherwise a local step.
function Cmd({ ui, action, value = 1, params, disabled = false, current = false, label, onClick, children }: {
  ui: UI; action?: string; value?: string | number; params?: Params; disabled?: boolean; current?: boolean; label?: string; onClick?: () => void; children: ReactNode;
}) {
  return <button type="button" className="computer-cmd" aria-label={label} aria-current={current ? 'true' : undefined} disabled={disabled || (!!action && !ui.interactive)}
    onClick={() => { onClick?.(); if (action) ui.act(action, { value, ...params }); }}>{children}</button>;
}
// Deleting takes two presses: the first asks, the second sends.
function Delete({ ui, action, value, name, params, verb = 'Delete' }: { ui: UI; action: string; value: number; name: string; params?: Params; verb?: string }) {
  const [asking, setAsking] = useState(false);
  if (!asking) return <Cmd ui={ui} disabled={!ui.interactive} onClick={() => setAsking(true)}>{verb.toUpperCase()}</Cmd>;
  return <span role="group" aria-label={`${verb} ${name}?`}>
    <Cmd ui={ui} action={action} value={value} params={params} onClick={() => setAsking(false)}>CONFIRM {verb.toUpperCase()}</Cmd>
    <Cmd ui={ui} onClick={() => setAsking(false)}>KEEP</Cmd>
  </span>;
}
function FileTable({ label, rows, empty, buttons }: { label: string; rows: ComputerFile[]; empty: string; buttons: (file: ComputerFile, name: string) => ReactNode }) {
  if (!rows.length) return <p className="computer-dim">{empty}</p>;
  return <table className="computer-table" aria-label={label}>
    <thead><tr><th scope="col">NAME</th><th scope="col" className="computer-num">SIZE</th><th scope="col">COMMANDS</th></tr></thead>
    <tbody>{rows.map((file, i) => { const name = str(file.name) || 'UNNAMED'; return <tr key={`${file.index}:${name}:${i}`}>
      <th scope="row">{name}</th><td className="computer-num">{kb(file.size_kb)}</td><td>{buttons(file, name)}</td></tr>; })}</tbody>
  </table>;
}
// The draft stays in the window and reaches the server only on Save. A new
// snapshot replaces the draft only when the server's own copy has changed.
function Editor({ ui, files, say }: { ui: UI; files: ComputerFiles; say: (line: string) => void }) {
  const open = files.open ?? {};
  const index = Number(open.index) || 0, savedName = str(open.name), savedBody = str(open.body);
  const [name, setName] = useState(savedName), [body, setBody] = useState(savedBody);
  const seen = useRef({ name: savedName, body: savedBody });
  useEffect(() => {
    if (seen.current.name !== savedName) setName(savedName);
    if (seen.current.body !== savedBody) setBody(savedBody);
    seen.current = { name: savedName, body: savedBody };
  }, [savedName, savedBody]);
  const maxChars = Number(files.max_chars) || 4000, maxName = Number(files.max_name) || 24;
  const changed = name !== savedName || body !== savedBody;
  const title = name.trim();
  const save = () => {
    if (!title) return say('Give the file a name before saving.');
    if (!files.drive) return say('No drive installed: nothing to save to.');
    const params = { value: index, name: title, body };
    if (bytes(JSON.stringify(params)) > PAYLOAD_LIMIT) return say('This file is too long to send. Shorten it and save again.');
    say('');
    ui.act('save_file', params);
  };
  return <section aria-label="File editor">
    <p>{index ? `EDITING ${savedName || 'UNNAMED'}` : 'NEW FILE'} <span className="computer-dim">- {changed ? 'not saved' : 'saved'}</span></p>
    <label className="computer-field">NAME <input type="text" value={name} maxLength={maxName} disabled={!ui.interactive} autoFocus={!index}
      onChange={event => setName(event.target.value)} /></label>
    <textarea className="computer-text" aria-label="File text" rows={9} spellCheck={false} value={body} maxLength={maxChars} disabled={!ui.interactive} autoFocus={!!index}
      onChange={event => setBody(event.target.value)} />
    <p className="computer-dim">{body.length} of {maxChars} characters</p>
    <p className="computer-prompt"><span aria-hidden="true">&gt;</span>
      <Cmd ui={ui} disabled={!ui.interactive} onClick={save}>SAVE</Cmd>
      {files.printer && index > 0 && <Cmd ui={ui} action="print_file" value={index} disabled={changed || !(Number(files.printer.paper) > 0)}>PRINT</Cmd>}
      <Cmd ui={ui} action="close_file">{changed ? 'CLOSE WITHOUT SAVING' : 'CLOSE'}</Cmd>
    </p>
    {files.printer && index > 0 && changed && <p className="computer-dim">Save before printing: the printer prints the saved copy.</p>}
  </section>;
}
function Files({ ui, files, say }: { ui: UI; files: ComputerFiles; say: (line: string) => void }) {
  if (files.open) return <Editor key={Number(files.open.index) || 0} ui={ui} files={files} say={say} />;
  const drive = files.drive, disk = files.disk, printer = files.printer;
  const paper = Number(printer?.paper) || 0;
  return <section aria-label="Files">
    <p>FILES {drive ? <span className="computer-dim">- {str(drive.name)}: {Number(drive.used_kb) || 0} of {kb(drive.capacity_kb)} used</span> : null}</p>
    {!drive ? <p>NO DRIVE INSTALLED. Fit a storage drive to keep files.</p> : <FileTable label="Files on the drive" rows={list(files.list)} empty="NO FILES." buttons={(file, name) => <>
      <Cmd ui={ui} action="open_file" value={Number(file.index)}>OPEN</Cmd>
      {printer && <Cmd ui={ui} action="print_file" value={Number(file.index)} disabled={!paper}>PRINT</Cmd>}
      {disk && <Cmd ui={ui} action="copy_to_disk" value={Number(file.index)}>COPY TO DISK</Cmd>}
      <Delete ui={ui} action="delete_file" value={Number(file.index)} name={name} />
    </>} />}
    <p>{disk ? <>DISK <span className="computer-dim">- {str(disk.name)}: {Number(disk.used_kb) || 0} of {kb(disk.capacity_kb)} used</span></> : <span className="computer-dim">NO DISK IN THE READER.</span>}</p>
    {disk && <FileTable label="Files on the disk" rows={list(disk.list)} empty="THE DISK IS EMPTY." buttons={(file, name) => <>
      {drive && <Cmd ui={ui} action="copy_from_disk" value={Number(file.index)}>COPY TO DRIVE</Cmd>}
      <Delete ui={ui} action="delete_disk_file" value={Number(file.index)} name={name} />
    </>} />}
    <p className="computer-dim">{printer ? `PRINTER READY - ${paper} ${paper === 1 ? 'sheet' : 'sheets'} of paper${paper ? '' : '. Load paper to print.'}` : 'NO PRINTER ATTACHED.'}</p>
    <p className="computer-prompt"><span aria-hidden="true">&gt;</span>
      {drive && <Cmd ui={ui} action="new_file">NEW FILE</Cmd>}
      {disk && <Cmd ui={ui} action="eject_disk">EJECT DISK</Cmd>}
      <Cmd ui={ui} action="home">HOME</Cmd>
    </p>
  </section>;
}
// ---- The wired network programs: Network, Mail, Chat, Board and Factory ----
// Each reads its own key of the snapshot, sent only while it is the active program.
type Say = (line: string) => void;
type Hold = (open: boolean) => void;
type Program<T> = { ui: UI; say: Say; hold: Hold } & T;
const LAN_TITLES: Record<string, string> = { net: 'NETWORK', mail: 'MAIL', chat: 'CHAT', board: 'BOARD', factory: 'FACTORY' };
// While a form or the chat line is on the screen the typed command line steps aside, so there is one place to type.
function useHold(hold: Hold) { useEffect(() => { hold(true); return () => hold(false); }, [hold]); }
// A draft is thrown away only when the server's answer to the send says it went; a refusal leaves it to be corrected.
function useSent(ui: UI, went: RegExp, clear: () => void) {
  const waiting = useRef(false);
  useEffect(() => { if (!waiting.current) return; waiting.current = false; if (went.test(str(ui.data.status))) clear(); }, [ui.data]);
  return () => { waiting.current = true; };
}
function send(ui: UI, say: Say, action: string, params: Params) {
  if (bytes(JSON.stringify(params)) > PAYLOAD_LIMIT) { say('This is too long to send. Shorten it and send again.'); return false; }
  say('');
  ui.act(action, params);
  return true;
}
function Head({ ui, title }: { ui: UI; title: string }) {
  const lan = ui.data.lan ?? {};
  return <p>{title} <span className="computer-dim">- {str(lan.hostname) || 'UNNAMED'}, address {Number(lan.address) || 0}</span></p>;
}
function Prompt({ children }: { children: ReactNode }) { return <p className="computer-prompt"><span aria-hidden="true">&gt;</span>{children}</p>; }
// Shown only when there is a choice; the one in use is marked with ">" as well as inverted.
function Servers({ ui, label, action, servers, current }: { ui: UI; label: string; action: string; servers: string[]; current: string }) {
  if (servers.length < 2) return null;
  return <p className="computer-prompt" role="group" aria-label={label}><span>{label.toUpperCase()}</span>
    {servers.map((name, i) => <Cmd key={i} ui={ui} action={action} value={name} current={name === current}>{name === current ? '> ' : ''}{name}</Cmd>)}</p>;
}
function Body({ ui, label, value, max, set, focus = false }: { ui: UI; label: string; value: string; max: number; set: (value: string) => void; focus?: boolean }) {
  return <>
    <textarea className="computer-text computer-text--short" aria-label={label} rows={5} spellCheck={false} value={value} maxLength={max} disabled={!ui.interactive} autoFocus={focus}
      onChange={event => set(event.target.value)} />
    <p className="computer-dim">{value.length} of {max} characters</p>
  </>;
}

function Rename({ ui, say, hold, current, max, close }: Program<{ current: string; max: number; close: () => void }>) {
  useHold(hold);
  const [name, setName] = useState(current);
  const set = () => {
    if (name.length < 2) return say('A hostname needs at least two letters or digits.');
    if (send(ui, say, 'net_rename', { value: 1, name })) close();
  };
  return <>
    <label className="computer-field">HOSTNAME <input type="text" value={name} maxLength={max} spellCheck={false} disabled={!ui.interactive} autoFocus
      onChange={event => setName(event.target.value.toUpperCase().replace(/[^A-Z0-9-]/g, ''))} onKeyDown={event => { if (event.key === 'Enter') set(); }} /></label>
    <p className="computer-dim">Letters, digits and dashes, up to {max} characters. Mail for this machine is addressed to this name.</p>
    <Prompt><Cmd ui={ui} disabled={!ui.interactive} onClick={set}>SET NAME</Cmd><Cmd ui={ui} onClick={close}>CANCEL</Cmd></Prompt>
  </>;
}
function Net({ ui, say, hold, net }: Program<{ net: ComputerNet }>) {
  const [renaming, setRenaming] = useState(false);
  const hosts = list(net.hosts), services = list(net.services);
  return <section aria-label="Network">
    <Head ui={ui} title="NETWORK" />
    <p>{Number(net.machines) || 0} {Number(net.machines) === 1 ? 'MACHINE' : 'MACHINES'} CONNECTED, ROOM FOR {Number(net.capacity) || 0}.</p>
    {hosts.length ? <table className="computer-table" aria-label="Machines on the network">
      <thead><tr><th scope="col" className="computer-num">ADDRESS</th><th scope="col">HOSTNAME</th><th scope="col">HOSTING</th></tr></thead>
      <tbody>{hosts.map((host, i) => <tr key={i}><td className="computer-num">{Number(host.address) || 0}</td>
        <th scope="row">{str(host.hostname) || 'UNNAMED'}{on(host.self) ? <span className="computer-dim"> (this machine)</span> : null}</th>
        <td>{list(host.services).map(str).join(', ') || '-'}</td></tr>)}</tbody>
    </table> : <p className="computer-dim">NO WORKING MACHINES FOUND.</p>}
    <p>SERVICES THIS MACHINE CAN HOST</p>
    <table className="computer-table" aria-label="Services this machine can host">
      <thead><tr><th scope="col">SERVICE</th><th scope="col">STATE</th><th scope="col">COMMANDS</th></tr></thead>
      <tbody>{services.map((service, i) => {
        const name = str(service.name) || str(service.id), running = on(service.on), reason = str(service.reason);
        return <tr key={i}>
          <th scope="row">{name}{on(service.verified) ? <div className="computer-dim">Needs a Discord-verified account.</div> : null}</th>
          <td>{running ? (reason ? `ON, NOT WORKING: ${reason}` : 'RUNNING') : reason ? `CANNOT HOST: ${reason}` : 'STOPPED'}</td>
          <td><Cmd ui={ui} action="net_service" value={str(service.id)} label={`${running ? 'STOP' : 'START'} ${name.toUpperCase()}`} disabled={!running && !!reason}>{running ? 'STOP' : 'START'}</Cmd></td>
        </tr>; })}</tbody>
    </table>
    {renaming ? <Rename ui={ui} say={say} hold={hold} current={str(ui.data.lan?.hostname)} max={Number(net.max_name) || 16} close={() => setRenaming(false)} />
      : <Prompt><Cmd ui={ui} disabled={!ui.interactive} onClick={() => setRenaming(true)}>RENAME</Cmd><Cmd ui={ui} action="home">HOME</Cmd></Prompt>}
  </section>;
}

type MailDraft = { to: string; subject: string; body: string };
function MailForm({ ui, say, hold, mail, draft, set, sent, close }: Program<{ mail: ComputerMail; draft: MailDraft; set: (draft: MailDraft) => void; sent: () => void; close: () => void }>) {
  useHold(hold);
  const submit = () => {
    const to = draft.to.trim();
    if (!to) return say('Address the mail to a hostname.');
    if (!draft.body.trim()) return say('Write something first.');
    if (send(ui, say, 'mail_send', { value: 1, to, subject: draft.subject.trim(), body: draft.body })) sent();
  };
  return <>
    <p>NEW MAIL <span className="computer-dim">- not sent</span></p>
    <label className="computer-field">TO <input type="text" value={draft.to} maxLength={40} spellCheck={false} placeholder="HOSTNAME OR HOSTNAME@SERVER" disabled={!ui.interactive} autoFocus={!draft.to}
      onChange={event => set({ ...draft, to: event.target.value.toUpperCase() })} /></label>
    <label className="computer-field">SUBJECT <input type="text" value={draft.subject} maxLength={Number(mail.max_subject) || 40} disabled={!ui.interactive}
      onChange={event => set({ ...draft, subject: event.target.value })} /></label>
    <Body ui={ui} label="Mail text" value={draft.body} max={Number(mail.max_body) || 1000} set={body => set({ ...draft, body })} focus={!!draft.to} />
    <p className="computer-dim">Mail to a machine is read on the machine with that hostname.</p>
    <Prompt><Cmd ui={ui} disabled={!ui.interactive} onClick={submit}>SEND</Cmd><Cmd ui={ui} onClick={close}>DISCARD</Cmd></Prompt>
  </>;
}
function Mail({ ui, say, hold, mail }: Program<{ mail: ComputerMail }>) {
  const [draft, setDraft] = useState<MailDraft | null>(null);
  const sent = useSent(ui, /^Mail sent/i, () => setDraft(null));
  const servers = list(mail.servers).map(str), inbox = list(mail.inbox), open = mail.open;
  const many = servers.length > 1;
  const write = (to = '', subject = '') => { say(''); setDraft({ to, subject, body: '' }); };
  return <section aria-label="Mail">
    <Head ui={ui} title="MAIL" />
    {!servers.length ? <>
      <p>NO MAIL SERVER ON THE NETWORK.</p><p className="computer-dim">Someone must host one: run NETWORK on a machine with a storage drive and start the mail server.</p>
      <Prompt><Cmd ui={ui} action="home">HOME</Cmd></Prompt>
    </> : draft ? <MailForm ui={ui} say={say} hold={hold} mail={mail} draft={draft} set={setDraft} sent={sent} close={() => setDraft(null)} />
    : open ? <>
      <dl className="computer-facts" aria-label="Message">
        <dt>FROM</dt><dd>{str(open.from)}</dd><dt>TO</dt><dd>{str(open.to)}@{str(open.server)}</dd><dt>SUBJECT</dt><dd>{str(open.subject)}</dd>
      </dl>
      <div className="computer-message">{str(open.body)}</div>
      <Prompt>
        <Cmd ui={ui} disabled={!ui.interactive} onClick={() => write(`${str(open.from)}@${str(open.server)}`, `RE: ${str(open.subject)}`.slice(0, Number(mail.max_subject) || 40))}>REPLY</Cmd>
        <Delete ui={ui} action="mail_delete" value={Number(open.index)} params={{ server: str(open.server) }} name={str(open.subject)} />
        <Cmd ui={ui} action="mail_close">CLOSE</Cmd>
      </Prompt>
    </> : <>
      <p className="computer-dim">{many ? `MAIL SERVERS: ${servers.join(', ')}` : `MAIL SERVER: ${servers[0]}`}</p>
      {inbox.length ? <table className="computer-table" aria-label="Inbox">
        <thead><tr><th scope="col">STATE</th><th scope="col">FROM</th><th scope="col">SUBJECT</th>{many && <th scope="col">SERVER</th>}<th scope="col">COMMANDS</th></tr></thead>
        <tbody>{inbox.map((row, i) => { const subject = str(row.subject) || '(no subject)'; return <tr key={`${row.server}:${row.index}:${i}`}>
          <td>{on(row.unread) ? 'NEW' : <span className="computer-dim">READ</span>}</td><td>{str(row.from)}</td><th scope="row">{subject}</th>{many && <td>{str(row.server)}</td>}
          <td><Cmd ui={ui} action="mail_open" value={Number(row.index)} params={{ server: str(row.server) }} label={`READ ${subject}`}>READ</Cmd>
            <Delete ui={ui} action="mail_delete" value={Number(row.index)} params={{ server: str(row.server) }} name={subject} /></td></tr>; })}</tbody>
      </table> : <p>NO MAIL FOR THIS MACHINE.</p>}
      <Prompt><Cmd ui={ui} disabled={!ui.interactive} onClick={() => write()}>WRITE</Cmd><Cmd ui={ui} action="home">HOME</Cmd></Prompt>
    </>}
  </section>;
}

function ChatRoom({ ui, say, hold, chat }: Program<{ chat: ComputerChat }>) {
  useHold(hold);
  const [text, setText] = useState('');
  const lines = list(chat.lines).map(str);
  const log = useRef<HTMLDivElement>(null);
  // Keep the newest line in view.
  useEffect(() => { if (log.current) log.current.scrollTop = log.current.scrollHeight; }, [lines.length, lines[lines.length - 1], str(chat.server)]);
  const speak = () => { const line = text.trim(); if (line && send(ui, say, 'chat_send', { value: 1, text: line })) setText(''); };
  return <>
    <p className="computer-dim">ROOM ON {str(chat.server)} - the last 50 lines, never saved.</p>
    <div className="computer-chat" role="log" aria-label="Chat lines" tabIndex={0} ref={log}>
      {lines.length ? lines.map((line, i) => { const cut = line.indexOf(': '); return <div key={i}>{cut > 0 ? <><span className="computer-dim">{line.slice(0, cut + 1)}</span>{line.slice(cut + 1)}</> : line}</div>; })
        : <div className="computer-dim">NO LINES YET.</div>}
    </div>
    <label className="computer-typed"><span aria-hidden="true">SAY&gt;</span><input type="text" aria-label="Say in chat" placeholder="TYPE A LINE AND PRESS ENTER" maxLength={Number(chat.max_line) || 200}
      value={text} disabled={!ui.interactive} autoFocus onChange={event => setText(event.target.value)} onKeyDown={event => { if (event.key === 'Enter') speak(); }} /></label>
    <Prompt><Cmd ui={ui} disabled={!ui.interactive || !text.trim()} onClick={speak}>SEND</Cmd><Cmd ui={ui} action="home">HOME</Cmd></Prompt>
  </>;
}
function Chat({ ui, say, hold, chat }: Program<{ chat: ComputerChat }>) {
  const servers = list(chat.servers).map(str);
  return <section aria-label="Chat">
    <Head ui={ui} title="CHAT" />
    {servers.length && chat.server ? <>
      <Servers ui={ui} label="Chat servers" action="chat_join" servers={servers} current={str(chat.server)} />
      <ChatRoom key={str(chat.server)} ui={ui} say={say} hold={hold} chat={chat} />
    </> : <>
      <p>NO CHAT SERVER ON THE NETWORK.</p><p className="computer-dim">Someone must host one: run NETWORK on a machine with a storage drive and start the chat server.</p>
      <Prompt><Cmd ui={ui} action="home">HOME</Cmd></Prompt>
    </>}
  </section>;
}

// fresh: a new thread, so the title is typed too; otherwise a reply in the open thread.
type PostDraft = { title: string; body: string; fresh: boolean };
function PostForm({ ui, say, hold, board, draft, set, sent, close }: Program<{ board: ComputerBoard; draft: PostDraft; set: (draft: PostDraft) => void; sent: () => void; close: () => void }>) {
  useHold(hold);
  const submit = () => {
    const title = draft.title.trim();
    if (!title || !draft.body.trim()) return say('A post needs a thread title and some text.');
    if (send(ui, say, 'board_post', { value: 1, title, body: draft.body })) sent();
  };
  return <>
    <p>{draft.fresh ? 'NEW THREAD' : 'REPLY'} <span className="computer-dim">- not posted</span></p>
    {draft.fresh && <label className="computer-field">TITLE <input type="text" value={draft.title} maxLength={40} disabled={!ui.interactive} autoFocus
      onChange={event => set({ ...draft, title: event.target.value })} /></label>}
    <Body ui={ui} label="Post text" value={draft.body} max={Number(board.max_body) || 600} set={body => set({ ...draft, body })} focus={!draft.fresh} />
    <p className="computer-dim">Everyone on the network can read the board.</p>
    <Prompt><Cmd ui={ui} disabled={!ui.interactive} onClick={submit}>POST</Cmd><Cmd ui={ui} onClick={close}>DISCARD</Cmd></Prompt>
  </>;
}
function Board({ ui, say, hold, board }: Program<{ board: ComputerBoard }>) {
  const [draft, setDraft] = useState<PostDraft | null>(null);
  const sent = useSent(ui, /^Posted/i, () => setDraft(null));
  const servers = list(board.servers).map(str), threads = list(board.threads), posts = board.posts ? list(board.posts) : null;
  const thread = str(board.thread), max = Number(board.max_threads) || 20, full = threads.length >= max;
  const form = draft && <PostForm ui={ui} say={say} hold={hold} board={board} draft={draft} set={setDraft} sent={sent} close={() => setDraft(null)} />;
  const write = (title: string, fresh: boolean) => { say(''); setDraft({ title, body: '', fresh }); };
  return <section aria-label="Board">
    <Head ui={ui} title="BOARD" />
    {!servers.length || !board.server ? <>
      <p>NO BULLETIN BOARD ON THE NETWORK.</p><p className="computer-dim">Someone must host one: run NETWORK on a machine with a storage drive and start the bulletin board.</p>
      <Prompt><Cmd ui={ui} action="home">HOME</Cmd></Prompt>
    </> : posts && thread ? <>
      <p>THREAD: {thread} <span className="computer-dim">- on {str(board.server)}{on(board.moderator) ? '. This machine is the board: you can remove posts.' : ''}</span></p>
      <ol className="computer-posts" aria-label={`Posts in ${thread}`}>{posts.map((post, i) => <li key={`${post.index}:${i}`}>
        <div><span className="computer-dim">{i + 1}. {str(post.author)} wrote:</span>
          {on(board.moderator) && <Delete ui={ui} action="board_delete" value={Number(post.index)} name={`post ${i + 1} by ${str(post.author)}`} verb="Remove" />}</div>
        <div className="computer-message">{str(post.body)}</div></li>)}</ol>
      {draft && !draft.fresh ? form : <Prompt><Cmd ui={ui} disabled={!ui.interactive} onClick={() => write(thread, false)}>REPLY</Cmd><Cmd ui={ui} action="board_back">BACK</Cmd><Cmd ui={ui} action="home">HOME</Cmd></Prompt>}
    </> : draft?.fresh ? form : <>
      <Servers ui={ui} label="Boards" action="board_join" servers={servers} current={str(board.server)} />
      <p className="computer-dim">BOARD ON {str(board.server)} - {threads.length} of {max} threads{full ? '. The board is full: no new threads.' : ''}</p>
      {threads.length ? <table className="computer-table" aria-label="Threads">
        <thead><tr><th scope="col">THREAD</th><th scope="col" className="computer-num">POSTS</th><th scope="col">LAST POST BY</th><th scope="col">COMMANDS</th></tr></thead>
        <tbody>{threads.map((row, i) => <tr key={i}><th scope="row">{str(row.title)}</th><td className="computer-num">{Number(row.posts) || 0}</td><td>{str(row.last)}</td>
          <td><Cmd ui={ui} action="board_thread" params={{ title: str(row.title) }} label={`OPEN ${str(row.title)}`}>OPEN</Cmd></td></tr>)}</tbody>
      </table> : <p>NO THREADS YET.</p>}
      <Prompt><Cmd ui={ui} disabled={!ui.interactive || full} onClick={() => write('', true)}>NEW THREAD</Cmd><Cmd ui={ui} action="home">HOME</Cmd></Prompt>
    </>}
  </section>;
}

function Factory({ ui, factory }: { ui: UI; factory: ComputerFactory }) {
  const monitors = list(factory.monitors);
  return <section aria-label="Factory">
    <Head ui={ui} title="FACTORY" />
    {monitors.length ? monitors.map((monitor, m) => { const rows = list(monitor.rows), where = str(monitor.where); return <div key={m}>
      <p>MONITOR AT {where}</p>
      {rows.length ? <table className="computer-table" aria-label={`Machines seen by the monitor at ${where}`}>
        <thead><tr><th scope="col">MACHINE</th><th scope="col">STATE</th><th scope="col" className="computer-num">PER MIN</th><th scope="col" className="computer-num">KW</th><th scope="col">DETAIL</th></tr></thead>
        <tbody>{rows.map((row, i) => <tr key={i}><th scope="row">{str(row.name)}</th><td>{str(row.state).toUpperCase()}</td>
          <td className="computer-num">{Number(row.rate) || 0}</td><td className="computer-num">{Number(row.power) || 0}</td><td>{str(row.detail) || '-'}</td></tr>)}</tbody>
      </table> : <p className="computer-dim">THIS MONITOR SEES NO MACHINES.</p>}
    </div>; }) : <><p>NO FACTORY MONITORS.</p><p className="computer-dim">No factory monitors stand on this network's cable. Build one on the data cable to see its machines here.</p></>}
    <Prompt><Cmd ui={ui} action="factory_refresh">REFRESH</Cmd><Cmd ui={ui} action="home">HOME</Cmd></Prompt>
  </section>;
}
// The active network program, the fault that keeps this machine off the network, or nothing when it is not one of them.
function Lan({ ui, say, hold }: { ui: UI; say: Say; hold: Hold }) {
  const { data } = ui;
  const active = str(data.active), fault = str(data.lan?.fault);
  if (!LAN_TITLES[active] || !data.lan) return null;
  if (fault) return <section aria-label={LAN_TITLES[active]}>
    <Head ui={ui} title={LAN_TITLES[active]} />
    <p>OFF THE NETWORK. {fault}</p>
    <Prompt><Cmd ui={ui} action="home">HOME</Cmd></Prompt>
  </section>;
  if (active === 'net' && data.net) return <Net ui={ui} say={say} hold={hold} net={data.net} />;
  if (active === 'mail' && data.mail) return <Mail ui={ui} say={say} hold={hold} mail={data.mail} />;
  if (active === 'chat' && data.chat) return <Chat ui={ui} say={say} hold={hold} chat={data.chat} />;
  if (active === 'board' && data.board) return <Board ui={ui} say={say} hold={hold} board={data.board} />;
  if (active === 'factory' && data.factory) return <Factory ui={ui} factory={data.factory} />;
  return null;
}
function Hardware({ ui }: { ui: UI }) {
  const { data } = ui;
  const open = on(data.case_open);
  const parts = list(data.hardware), empty = list(data.empty_slots);
  return <section aria-label="Hardware">
    <p>HARDWARE <span className="computer-dim">- {str(data.name)}</span></p>
    <p>{open ? 'CASE OPEN. Parts can be removed.' : 'CASE CLOSED. Open the case with a screwdriver to remove parts.'}</p>
    {parts.length || empty.length ? <table className="computer-table" aria-label="Installed parts">
      <thead><tr><th scope="col">SLOT</th><th scope="col">PART</th><th scope="col">DETAIL</th><th scope="col">{open ? 'COMMANDS' : ''}</th></tr></thead>
      <tbody>
        {parts.map((part, i) => <tr key={`part${i}`}><th scope="row">{str(part.slot_label) || str(part.slot)}</th><td>{str(part.name)}</td><td>{str(part.detail) || '-'}</td>
          <td>{open && <Cmd ui={ui} action="remove_module" value={Number(part.index)}>REMOVE</Cmd>}</td></tr>)}
        {empty.map((slot, i) => <tr key={`empty${i}`}><th scope="row">{str(slot.slot_label) || str(slot.slot)}</th><td className="computer-dim">(empty)</td><td>-</td><td /></tr>)}
      </tbody>
    </table> : <p>NO PARTS FOUND.</p>}
  </section>;
}
function Home({ ui, help, run }: { ui: UI; help: boolean; run: (line: string) => void }) {
  const { data } = ui;
  const programs = list(data.programs);
  return <section aria-label="Terminal">
    <div className="computer-log" role="log" aria-label="Start-up messages">{list(data.boot_lines).map((line, i) => <div key={i}>{str(line)}</div>)}</div>
    {programs.length ? <ul className="computer-programs" aria-label="Programs">{programs.map((program, i) => <li key={i}>
      {str(program.name).toUpperCase()} - {str(program.desc)}{on(program.available) ? '' : ` [NOT AVAILABLE${program.reason ? `: ${str(program.reason)}` : ''}]`}</li>)}</ul>
      : <p>NO PROGRAMS INSTALLED.</p>}
    {help && <div className="computer-help" aria-label="Help">
      <div>RUN name - start a program</div><div>HARDWARE - list the parts inside</div><div>OFF - switch the machine off</div>
      <div>Press a command below, or type it and press Enter.</div>
    </div>}
    <p className="computer-prompt"><span aria-hidden="true">&gt;</span>
      {programs.map((program, i) => <Cmd key={i} ui={ui} action="open_program" value={str(program.id)} disabled={!on(program.available)}>RUN {str(program.name).toUpperCase()}</Cmd>)}
      <Cmd ui={ui} onClick={() => run('HELP')}>HELP</Cmd>
    </p>
  </section>;
}
function CliShell(ui: UI) {
  const { data } = ui;
  const [tab, setTab] = useState(str(data.tab) === 'hardware' ? 'hardware' : 'terminal');
  const [help, setHelp] = useState(false);
  const [note, setNote] = useState('');
  const [typed, setTyped] = useState('');
  const [held, setHeld] = useState(false);
  const active = str(data.active);
  const files = active === 'files' && data.files ? data.files : null;
  // Typed commands are shortcuts for the buttons; anything else is answered here.
  const run = (line: string) => {
    const words = line.trim().toUpperCase().split(/\s+/).filter(Boolean);
    setNote('');
    if (!words.length) return;
    const rest = words.slice(1).join(' ');
    if (words[0] === 'HELP') { setTab('terminal'); setHelp(true); if (active) ui.act('home', { value: 1 }); return; }
    if (words[0] === 'HARDWARE') return setTab('hardware');
    if (words[0] === 'TERMINAL') return setTab('terminal');
    if (words[0] === 'HOME') { setTab('terminal'); if (active) ui.act('home', { value: 1 }); return; }
    if (words[0] === 'OFF' || line.trim().toUpperCase() === 'POWER OFF') return ui.act('power', { value: 1 });
    if (words[0] === 'RUN') {
      const program = list(data.programs).find(row => str(row.name).toUpperCase() === rest || str(row.id).toUpperCase() === rest);
      if (!program) return setNote(`NO PROGRAM CALLED ${rest || '(nothing)'}. TYPE HELP.`);
      if (!on(program.available)) return setNote(`${str(program.name).toUpperCase()} IS NOT AVAILABLE${program.reason ? `: ${str(program.reason)}` : '.'}`);
      setTab('terminal');
      return ui.act('open_program', { value: str(program.id) });
    }
    setNote(`UNKNOWN COMMAND ${words[0]}. TYPE HELP.`);
  };
  if (!on(data.powered)) return <div className="computer computer-cli"><p role="status">NO POWER.</p><p className="computer-dim">The machine is switched off or has no electricity.</p></div>;
  const status = note || str(data.status);
  const program = files ? <Files ui={ui} files={files} say={setNote} /> : Lan({ ui, say: setNote, hold: setHeld });
  return <div className="computer computer-cli">
    <div className="computer-bar">
      <span className="computer-title">{str(data.os_name).toUpperCase()} <span className="computer-dim">{str(data.os_version)}</span></span>
      <span role="group" aria-label="Views">
        <Cmd ui={ui} current={tab === 'terminal'} onClick={() => setTab('terminal')}>{tab === 'terminal' ? '> ' : ''}TERMINAL</Cmd>
        <Cmd ui={ui} current={tab === 'hardware'} onClick={() => setTab('hardware')}>{tab === 'hardware' ? '> ' : ''}HARDWARE</Cmd>
      </span>
      <Cmd ui={ui} action="power">POWER OFF</Cmd>
    </div>
    {tab === 'hardware' && <Hardware ui={ui} />}
    {/* The program stays in the window behind the Hardware view, so a draft survives a look at the parts. */}
    <div hidden={tab === 'hardware'}>{program ? program
      : active ? <section><p>{active.toUpperCase()} cannot be shown on this screen.</p><Prompt><Cmd ui={ui} action="home">HOME</Cmd></Prompt></section>
      : <Home ui={ui} help={help} run={run} />}</div>
    <p className="computer-status" role="status">{status ? `* ${status}` : ''}</p>
    {!files?.open && !(held && tab === 'terminal') && <label className="computer-typed"><span aria-hidden="true">&gt;</span><input type="text" aria-label="Type a command" placeholder="TYPE A COMMAND, E.G. HELP" maxLength={40}
      spellCheck={false} value={typed} disabled={!ui.interactive} onChange={event => setTyped(event.target.value)}
      onKeyDown={event => { if (event.key === 'Enter') { run(typed); setTyped(''); } }} /></label>}
  </div>;
}
const shells: Record<string, ComponentType<UI>> = { cli: CliShell };
export function Computer(ui: UI) {
  const Shell = shells[str(ui.data.shell)] ?? CliShell;
  return <Shell {...ui} />;
}
