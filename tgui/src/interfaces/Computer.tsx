import { type ComponentType, createContext, type Dispatch, type KeyboardEvent, type ReactNode, type SetStateAction, useContext, useEffect, useRef, useState } from 'react';
import type { ComputerBoard, ComputerChat, ComputerData, ComputerDirectory, ComputerFactory, ComputerFile, ComputerFiles, ComputerMail, ComputerManifestDepartment, ComputerMarket, ComputerMessenger, ComputerNet, ComputerRegistry, ComputerSmartHome, ComputerUplink, ComputerWeb } from '../data';
import type { Params, ScreenProps } from '../types';
import { list, str } from './common';

// The modular computer. One window for every machine: data.shell picks the
// look and each shell reads the same snapshot and sends the same actions.
// "cli" is the 1969 command line, "desktop" the 2013 desktop and "mobile" the 2026 phone; a new one joins the shells table below.
// The program screens are written once, in the command line's capitals: the desktop and the phone show the same fixed
// words in sentence case (U, Th and Cmd below) and restyle the same class names, so no program is written twice.
type UI = ScreenProps<ComputerData>;
// The server refuses an action payload over 8192 bytes; a save that would not
// fit is stopped here with a plain message instead of vanishing.
export const PAYLOAD_LIMIT = 8000;
const bytes = (value: string) => typeof TextEncoder === 'function' ? new TextEncoder().encode(value).length : unescape(encodeURIComponent(value)).length;
// Enter confirms the current IME candidate before it can submit a finished line.
function isSubmitEnter(event: KeyboardEvent<HTMLInputElement>) {
  return event.key === 'Enter' && !event.nativeEvent.isComposing;
}
const on = (value: unknown) => value === true || value === 1;
const kb = (value: unknown) => `${Number(value) || 0} KB`;

// True inside the desktop and phone shells.
const Desk = createContext(false);
// The command line's capitals as a desktop writes them: "COPY TO DISK" becomes "Copy to disk". Only for the window's own
// fixed words; names and text from the server are never passed through it.
export function sentence(text: string) {
  return text.toLowerCase().replace(/(^\s*|[.?!]\s+)([a-z])/g, (_, gap: string, letter: string) => gap + letter.toUpperCase()).replace(/\b(kb|kw|ok)\b/g, word => word.toUpperCase());
}
function useWords() { const desk = useContext(Desk); return (text: string) => desk ? sentence(text) : text; }
function U({ children }: { children: string }) { return useWords()(children); }
function Th({ num = false, children }: { num?: boolean; children: string }) { return <th scope="col" className={num ? 'computer-num' : undefined}><U>{children}</U></th>; }
// The mark on the choice in use, so it never rests on colour alone.
function Mark({ on: shown }: { on: boolean }) { const desk = useContext(Desk); return shown ? (desk ? '\u2713 ' : '> ') : ''; }
// A command on the screen: a server action when it has one, otherwise a local step. plain: the words are a name
// from the server and stay as they are. The desktop leaves out HOME: its window's close button does that.
function Cmd({ ui, action, value = 1, params, disabled = false, current = false, plain = false, link = false, label, onClick, children }: {
  ui: UI; action?: string; value?: string | number; params?: Params; disabled?: boolean; current?: boolean; plain?: boolean; link?: boolean; label?: string; onClick?: () => void; children: ReactNode;
}) {
  const desk = useContext(Desk);
  if (desk && action === 'home') return null;
  return <button type="button" className={link ? 'computer-cmd computer-link' : 'computer-cmd'} aria-label={label} aria-current={current ? 'true' : undefined} disabled={disabled || (!!action && !ui.interactive)}
    onClick={() => { onClick?.(); if (action) ui.act(action, { value, ...params }); }}>{desk && !plain && typeof children === 'string' ? sentence(children) : children}</button>;
}
// Deleting takes two presses: the first asks, the second sends.
function Delete({ ui, action, value, name, params, verb = 'Delete' }: { ui: UI; action: string; value: number; name: string; params?: Params; verb?: string }) {
  const [asking, setAsking] = useState(false);
  if (!asking) return <Cmd ui={ui} disabled={!ui.interactive} onClick={() => setAsking(true)}>{verb.toUpperCase()}</Cmd>;
  return <span role="group" aria-label={`${verb} ${name}?`}>
    <Cmd ui={ui} action={action} value={value} params={params} onClick={() => setAsking(false)}>{`CONFIRM ${verb.toUpperCase()}`}</Cmd>
    <Cmd ui={ui} onClick={() => setAsking(false)}>KEEP</Cmd>
  </span>;
}
function FileTable({ label, rows, empty, buttons }: { label: string; rows: ComputerFile[]; empty: string; buttons: (file: ComputerFile, name: string) => ReactNode }) {
  if (!rows.length) return <p className="computer-dim"><U>{empty}</U></p>;
  return <table className="computer-table" aria-label={label}>
    <thead><tr><Th>NAME</Th><Th num>SIZE</Th><Th>COMMANDS</Th></tr></thead>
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
    <p><U>{index ? 'EDITING' : 'NEW FILE'}</U>{index ? ` ${savedName || 'UNNAMED'}` : ''} <span className="computer-dim">- {changed ? 'not saved' : 'saved'}</span></p>
    <label className="computer-field"><U>NAME</U> <input type="text" value={name} maxLength={maxName} disabled={!ui.interactive} autoFocus={!index}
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
    <p><U>FILES</U> {drive ? <span className="computer-dim">- {str(drive.name)}: {Number(drive.used_kb) || 0} of {kb(drive.capacity_kb)} used</span> : null}</p>
    {!drive ? <p><U>NO DRIVE INSTALLED. Fit a storage drive to keep files.</U></p> : <FileTable label="Files on the drive" rows={list(files.list)} empty="NO FILES." buttons={(file, name) => <>
      <Cmd ui={ui} action="open_file" value={Number(file.index)}>OPEN</Cmd>
      {printer && <Cmd ui={ui} action="print_file" value={Number(file.index)} disabled={!paper}>PRINT</Cmd>}
      {disk && <Cmd ui={ui} action="copy_to_disk" value={Number(file.index)}>COPY TO DISK</Cmd>}
      <Delete ui={ui} action="delete_file" value={Number(file.index)} name={name} />
    </>} />}
    <p>{disk ? <><U>DISK</U> <span className="computer-dim">- {str(disk.name)}: {Number(disk.used_kb) || 0} of {kb(disk.capacity_kb)} used</span></> : <span className="computer-dim"><U>NO DISK IN THE READER.</U></span>}</p>
    {disk && <FileTable label="Files on the disk" rows={list(disk.list)} empty="THE DISK IS EMPTY." buttons={(file, name) => <>
      {drive && <Cmd ui={ui} action="copy_from_disk" value={Number(file.index)}>COPY TO DRIVE</Cmd>}
      <Delete ui={ui} action="delete_disk_file" value={Number(file.index)} name={name} />
    </>} />}
    <p className="computer-dim"><U>{printer ? `PRINTER READY - ${paper} ${paper === 1 ? 'sheet' : 'sheets'} of paper${paper ? '' : '. Load paper to print.'}` : 'NO PRINTER ATTACHED.'}</U></p>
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
const LAN_TITLES: Record<string, string> = { net: 'NETWORK', mail: 'MAIL', chat: 'CHAT', board: 'BOARD', factory: 'FACTORY', dir: 'DIRECTORY', web: 'BROWSER', market: 'MARKET', registry: 'REGISTRY', smarthome: 'SMART HOME' };
// The crew programs of a round map with a crew. They need no network, so they are not in the table above.
const CREW_TITLES: Record<string, string> = { manifest: 'CREW MANIFEST', messenger: 'MESSENGER', uplink: 'UPLINK' };
const PROGRAM_TITLES: Record<string, string> = { ...LAN_TITLES, ...CREW_TITLES };
// While a form or the chat line is on the screen the typed command line steps aside, so there is one place to type.
function useHold(hold: Hold) { useEffect(() => { hold(true); return () => hold(false); }, [hold]); }
type SubmitDraft = (action: string, params: Params) => void;
let draftSequence = 0;
// Replies are scoped to a window. Match the submission as well as the draft:
// two clicks may both be in flight, and typing after either click creates a new draft.
function useDraftSubmit<Draft>(ui: UI, say: Say, went: RegExp, draft: Draft | null, setDraft: Dispatch<SetStateAction<Draft | null>>): SubmitDraft {
  const pending = useRef<{ id: string; draft: Draft } | null>(null);
  const reply = ui.data.draft_reply;
  useEffect(() => {
    const submitted = pending.current;
    if (!submitted || reply?.id !== submitted.id) return;
    pending.current = null;
    if (went.test(reply.status)) setDraft(current => current === submitted.draft ? null : current);
  }, [reply, went, setDraft]);
  return (action, params) => {
    const id = `${Date.now()}-${++draftSequence}`;
    if (draft !== null && send(ui, say, action, { ...params, draft_id: id })) pending.current = { id, draft };
  };
}
function send(ui: UI, say: Say, action: string, params: Params) {
  if (bytes(JSON.stringify(params)) > PAYLOAD_LIMIT) { say('This is too long to send. Shorten it and send again.'); return false; }
  say('');
  ui.act(action, params);
  return true;
}
function Head({ ui, title }: { ui: UI; title: string }) {
  const lan = ui.data.lan ?? {};
  // The desktop's window bar already names the program.
  if (useContext(Desk)) return <p className="computer-dim">This machine: {str(lan.hostname) || 'UNNAMED'}, address {Number(lan.address) || 0}</p>;
  return <p>{title} <span className="computer-dim">- {str(lan.hostname) || 'UNNAMED'}, address {Number(lan.address) || 0}</span></p>;
}
// No machine in reach hosts the service this program needs.
function NoServer({ ui, none, what, children }: { ui: UI; none: string; what: string; children?: ReactNode }) {
  const desk = useContext(Desk);
  return <>
    <p><U>{none}</U></p><p className="computer-dim">Someone must host one: {desk ? 'open Network' : 'run NETWORK'} on a machine with a storage drive and start the {what}.</p>
    {children}
    <Prompt><Cmd ui={ui} action="home">HOME</Cmd></Prompt>
  </>;
}
function Prompt({ children }: { children: ReactNode }) { return <p className="computer-prompt"><span aria-hidden="true">&gt;</span>{children}</p>; }
// Shown only when there is a choice; the one in use is marked with ">" as well as inverted.
function Servers({ ui, label, action, servers, current }: { ui: UI; label: string; action: string; servers: string[]; current: string }) {
  if (servers.length < 2) return null;
  return <p className="computer-prompt" role="group" aria-label={label}><span><U>{label.toUpperCase()}</U></span>
    {servers.map((name, i) => <Cmd key={i} ui={ui} action={action} value={name} current={name === current} plain><Mark on={name === current} />{name}</Cmd>)}</p>;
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
    <label className="computer-field"><U>HOSTNAME</U> <input type="text" value={name} maxLength={max} spellCheck={false} disabled={!ui.interactive} autoFocus
      onChange={event => setName(event.target.value.toUpperCase().replace(/[^A-Z0-9-]/g, ''))} onKeyDown={event => { if (isSubmitEnter(event)) set(); }} /></label>
    <p className="computer-dim">Letters, digits and dashes, up to {max} characters. Mail for this machine is addressed to this name.</p>
    <Prompt><Cmd ui={ui} disabled={!ui.interactive} onClick={set}>SET NAME</Cmd><Cmd ui={ui} onClick={close}>CANCEL</Cmd></Prompt>
  </>;
}
function Net({ ui, say, hold, net }: Program<{ net: ComputerNet }>) {
  const [renaming, setRenaming] = useState(false);
  const hosts = list(net.hosts), services = list(net.services);
  return <section aria-label="Network">
    <Head ui={ui} title="NETWORK" />
    <p><U>{`${Number(net.machines) || 0} ${Number(net.machines) === 1 ? 'MACHINE' : 'MACHINES'} CONNECTED, ROOM FOR ${Number(net.capacity) || 0}.`}</U></p>
    {hosts.length ? <table className="computer-table" aria-label="Machines on the network">
      <thead><tr><Th num>ADDRESS</Th><Th>HOSTNAME</Th><Th>HOSTING</Th></tr></thead>
      <tbody>{hosts.map((host, i) => <tr key={i}><td className="computer-num">{Number(host.address) || 0}</td>
        <th scope="row">{str(host.hostname) || 'UNNAMED'}{on(host.self) ? <span className="computer-dim"> (this machine)</span> : null}</th>
        <td>{list(host.services).map(str).join(', ') || '-'}</td></tr>)}</tbody>
    </table> : <p className="computer-dim"><U>NO WORKING MACHINES FOUND.</U></p>}
    <p><U>SERVICES THIS MACHINE CAN HOST</U></p>
    <table className="computer-table" aria-label="Services this machine can host">
      <thead><tr><Th>SERVICE</Th><Th>STATE</Th><Th>COMMANDS</Th></tr></thead>
      <tbody>{services.map((service, i) => {
        const name = str(service.name) || str(service.id), running = on(service.on), reason = str(service.reason);
        return <tr key={i}>
          <th scope="row">{name}{on(service.verified) ? <div className="computer-dim">Needs a Discord-verified account.</div> : null}</th>
          <td><U>{running ? (reason ? 'ON, NOT WORKING:' : 'RUNNING') : reason ? 'CANNOT HOST:' : 'STOPPED'}</U>{reason ? ` ${reason}` : ''}</td>
          <td><Cmd ui={ui} action="net_service" value={str(service.id)} label={`${running ? 'STOP' : 'START'} ${name.toUpperCase()}`} disabled={!running && !!reason}>{running ? 'STOP' : 'START'}</Cmd></td>
        </tr>; })}</tbody>
    </table>
    {renaming ? <Rename ui={ui} say={say} hold={hold} current={str(ui.data.lan?.hostname)} max={Number(net.max_name) || 16} close={() => setRenaming(false)} />
      : <Prompt><Cmd ui={ui} disabled={!ui.interactive} onClick={() => setRenaming(true)}>RENAME</Cmd><Cmd ui={ui} action="home">HOME</Cmd></Prompt>}
  </section>;
}

type MailDraft = { to: string; subject: string; body: string };
function MailForm({ ui, say, hold, mail, draft, set, submitDraft, close }: Program<{ mail: ComputerMail; draft: MailDraft; set: (draft: MailDraft) => void; submitDraft: SubmitDraft; close: () => void }>) {
  useHold(hold);
  const submit = () => {
    const to = draft.to.trim();
    if (!to) return say('Address the mail to a hostname.');
    if (!draft.body.trim()) return say('Write something first.');
    submitDraft('mail_send', { value: 1, to, subject: draft.subject.trim(), body: draft.body });
  };
  return <>
    <p><U>NEW MAIL</U> <span className="computer-dim">- not sent</span></p>
    <label className="computer-field"><U>TO</U> <input type="text" value={draft.to} maxLength={40} spellCheck={false} placeholder="HOSTNAME OR HOSTNAME@SERVER" disabled={!ui.interactive} autoFocus={!draft.to}
      onChange={event => set({ ...draft, to: event.target.value.toUpperCase() })} /></label>
    <label className="computer-field"><U>SUBJECT</U> <input type="text" value={draft.subject} maxLength={Number(mail.max_subject) || 40} disabled={!ui.interactive}
      onChange={event => set({ ...draft, subject: event.target.value })} /></label>
    <Body ui={ui} label="Mail text" value={draft.body} max={Number(mail.max_body) || 1000} set={body => set({ ...draft, body })} focus={!!draft.to} />
    <p className="computer-dim">Mail to a machine is read on the machine with that hostname.</p>
    <Prompt><Cmd ui={ui} disabled={!ui.interactive} onClick={submit}>SEND</Cmd><Cmd ui={ui} onClick={close}>DISCARD</Cmd></Prompt>
  </>;
}
function Mail({ ui, say, hold, mail }: Program<{ mail: ComputerMail }>) {
  const [draft, setDraft] = useState<MailDraft | null>(null);
  const submitDraft = useDraftSubmit(ui, say, /^Mail sent/i, draft, setDraft);
  const servers = list(mail.servers).map(str), inbox = list(mail.inbox), open = mail.open;
  const many = servers.length > 1;
  const write = (to = '', subject = '') => { say(''); setDraft({ to, subject, body: '' }); };
  return <section aria-label="Mail">
    <Head ui={ui} title="MAIL" />
    {!servers.length ? <NoServer ui={ui} none="NO MAIL SERVER ON THE NETWORK." what="mail server" />
    : draft ? <MailForm ui={ui} say={say} hold={hold} mail={mail} draft={draft} set={setDraft} submitDraft={submitDraft} close={() => setDraft(null)} />
    : open ? <>
      <dl className="computer-facts" aria-label="Message">
        <dt><U>FROM</U></dt><dd>{str(open.from)}</dd><dt><U>TO</U></dt><dd>{str(open.to)}@{str(open.server)}</dd><dt><U>SUBJECT</U></dt><dd>{str(open.subject)}</dd>
      </dl>
      <div className="computer-message">{str(open.body)}</div>
      <Prompt>
        <Cmd ui={ui} disabled={!ui.interactive} onClick={() => write(`${str(open.from)}@${str(open.server)}`, `RE: ${str(open.subject)}`.slice(0, Number(mail.max_subject) || 40))}>REPLY</Cmd>
        <Delete ui={ui} action="mail_delete" value={Number(open.index)} params={{ server: str(open.server) }} name={str(open.subject)} />
        <Cmd ui={ui} action="mail_close">CLOSE</Cmd>
      </Prompt>
    </> : <>
      <p className="computer-dim"><U>{many ? 'MAIL SERVERS:' : 'MAIL SERVER:'}</U> {many ? servers.join(', ') : servers[0]}</p>
      {inbox.length ? <table className="computer-table" aria-label="Inbox">
        <thead><tr><Th>STATE</Th><Th>FROM</Th><Th>SUBJECT</Th>{many && <Th>SERVER</Th>}<Th>COMMANDS</Th></tr></thead>
        <tbody>{inbox.map((row, i) => { const subject = str(row.subject) || '(no subject)'; return <tr key={`${row.server}:${row.index}:${i}`}>
          <td>{on(row.unread) ? <U>NEW</U> : <span className="computer-dim"><U>READ</U></span>}</td><td>{str(row.from)}</td><th scope="row">{subject}</th>{many && <td>{str(row.server)}</td>}
          <td><Cmd ui={ui} action="mail_open" value={Number(row.index)} params={{ server: str(row.server) }} label={`READ ${subject}`}>READ</Cmd>
            <Delete ui={ui} action="mail_delete" value={Number(row.index)} params={{ server: str(row.server) }} name={subject} /></td></tr>; })}</tbody>
      </table> : <p><U>NO MAIL FOR THIS MACHINE.</U></p>}
      <Prompt><Cmd ui={ui} disabled={!ui.interactive} onClick={() => write()}>WRITE</Cmd><Cmd ui={ui} action="home">HOME</Cmd></Prompt>
    </>}
  </section>;
}

function ChatRoom({ ui, say, hold, chat }: Program<{ chat: ComputerChat }>) {
  useHold(hold);
  const [text, setText] = useState('');
  const words = useWords();
  const lines = list(chat.lines).map(str);
  const log = useRef<HTMLDivElement>(null);
  // Keep the newest line in view.
  useEffect(() => { if (log.current) log.current.scrollTop = log.current.scrollHeight; }, [lines.length, lines[lines.length - 1], str(chat.server)]);
  const speak = () => { const line = text.trim(); if (line && send(ui, say, 'chat_send', { value: 1, text: line })) setText(''); };
  return <>
    <p className="computer-dim"><U>ROOM ON</U> {str(chat.server)} - the last 50 lines, never saved.</p>
    <div className="computer-chat" role="log" aria-label="Chat lines" tabIndex={0} ref={log}>
      {lines.length ? lines.map((line, i) => { const cut = line.indexOf(': '); return <div key={i}>{cut > 0 ? <><span className="computer-dim">{line.slice(0, cut + 1)}</span>{line.slice(cut + 1)}</> : line}</div>; })
        : <div className="computer-dim"><U>NO LINES YET.</U></div>}
    </div>
    <label className="computer-typed"><span aria-hidden="true">SAY&gt;</span><input type="text" aria-label="Say in chat" placeholder={words('TYPE A LINE AND PRESS ENTER')} maxLength={Number(chat.max_line) || 200}
      value={text} disabled={!ui.interactive} autoFocus onChange={event => setText(event.target.value)} onKeyDown={event => { if (isSubmitEnter(event)) speak(); }} /></label>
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
    </> : <NoServer ui={ui} none="NO CHAT SERVER ON THE NETWORK." what="chat server" />}
  </section>;
}

// fresh: a new thread, so the title is typed too; otherwise a reply in the open thread.
type PostDraft = { title: string; body: string; fresh: boolean };
function PostForm({ ui, say, hold, board, draft, set, submitDraft, close }: Program<{ board: ComputerBoard; draft: PostDraft; set: (draft: PostDraft) => void; submitDraft: SubmitDraft; close: () => void }>) {
  useHold(hold);
  const submit = () => {
    const title = draft.title.trim();
    if (!title || !draft.body.trim()) return say('A post needs a thread title and some text.');
    submitDraft('board_post', { value: 1, title, body: draft.body });
  };
  return <>
    <p><U>{draft.fresh ? 'NEW THREAD' : 'REPLY'}</U> <span className="computer-dim">- not posted</span></p>
    {draft.fresh && <label className="computer-field"><U>TITLE</U> <input type="text" value={draft.title} maxLength={40} disabled={!ui.interactive} autoFocus
      onChange={event => set({ ...draft, title: event.target.value })} /></label>}
    <Body ui={ui} label="Post text" value={draft.body} max={Number(board.max_body) || 600} set={body => set({ ...draft, body })} focus={!draft.fresh} />
    <p className="computer-dim">Everyone on the network can read the board.</p>
    <Prompt><Cmd ui={ui} disabled={!ui.interactive} onClick={submit}>POST</Cmd><Cmd ui={ui} onClick={close}>DISCARD</Cmd></Prompt>
  </>;
}
function Board({ ui, say, hold, board }: Program<{ board: ComputerBoard }>) {
  const [draft, setDraft] = useState<PostDraft | null>(null);
  const submitDraft = useDraftSubmit(ui, say, /^Posted/i, draft, setDraft);
  const servers = list(board.servers).map(str), threads = list(board.threads), posts = board.posts ? list(board.posts) : null;
  const thread = str(board.thread), max = Number(board.max_threads) || 20, full = threads.length >= max;
  const form = draft && <PostForm ui={ui} say={say} hold={hold} board={board} draft={draft} set={setDraft} submitDraft={submitDraft} close={() => setDraft(null)} />;
  const write = (title: string, fresh: boolean) => { say(''); setDraft({ title, body: '', fresh }); };
  return <section aria-label="Board">
    <Head ui={ui} title="BOARD" />
    {!servers.length || !board.server ? <NoServer ui={ui} none="NO BULLETIN BOARD ON THE NETWORK." what="bulletin board" />
    : posts && thread ? <>
      <p><U>THREAD:</U> {thread} <span className="computer-dim">- on {str(board.server)}{on(board.moderator) ? '. This machine is the board: you can remove posts.' : ''}</span></p>
      <ol className="computer-posts" aria-label={`Posts in ${thread}`}>{posts.map((post, i) => <li key={`${post.index}:${i}`}>
        <div><span className="computer-dim">{i + 1}. {str(post.author)} wrote:</span>
          {on(board.moderator) && <Delete ui={ui} action="board_delete" value={Number(post.index)} name={`post ${i + 1} by ${str(post.author)}`} verb="Remove" />}</div>
        <div className="computer-message">{str(post.body)}</div></li>)}</ol>
      {draft && !draft.fresh ? form : <Prompt><Cmd ui={ui} disabled={!ui.interactive} onClick={() => write(thread, false)}>REPLY</Cmd><Cmd ui={ui} action="board_back">BACK</Cmd><Cmd ui={ui} action="home">HOME</Cmd></Prompt>}
    </> : draft?.fresh ? form : <>
      <Servers ui={ui} label="Boards" action="board_join" servers={servers} current={str(board.server)} />
      <p className="computer-dim"><U>BOARD ON</U> {str(board.server)} - {threads.length} of {max} threads{full ? '. The board is full: no new threads.' : ''}</p>
      {threads.length ? <table className="computer-table" aria-label="Threads">
        <thead><tr><Th>THREAD</Th><Th num>POSTS</Th><Th>LAST POST BY</Th><Th>COMMANDS</Th></tr></thead>
        <tbody>{threads.map((row, i) => <tr key={i}><th scope="row">{str(row.title)}</th><td className="computer-num">{Number(row.posts) || 0}</td><td>{str(row.last)}</td>
          <td><Cmd ui={ui} action="board_thread" params={{ title: str(row.title) }} label={`OPEN ${str(row.title)}`}>OPEN</Cmd></td></tr>)}</tbody>
      </table> : <p><U>NO THREADS YET.</U></p>}
      <Prompt><Cmd ui={ui} disabled={!ui.interactive || full} onClick={() => write('', true)}>NEW THREAD</Cmd><Cmd ui={ui} action="home">HOME</Cmd></Prompt>
    </>}
  </section>;
}

function Factory({ ui, factory }: { ui: UI; factory: ComputerFactory }) {
  const monitors = list(factory.monitors);
  return <section aria-label="Factory">
    <Head ui={ui} title="FACTORY" />
    {monitors.length ? monitors.map((monitor, m) => { const rows = list(monitor.rows), where = str(monitor.where); return <div key={m}>
      <p><U>MONITOR AT</U> {where}</p>
      {rows.length ? <table className="computer-table" aria-label={`Machines seen by the monitor at ${where}`}>
        <thead><tr><Th>MACHINE</Th><Th>STATE</Th><Th num>PER MIN</Th><Th num>KW</Th><Th>DETAIL</Th></tr></thead>
        <tbody>{rows.map((row, i) => <tr key={i}><th scope="row">{str(row.name)}</th><td><U>{str(row.state).toUpperCase()}</U></td>
          <td className="computer-num">{Number(row.rate) || 0}</td><td className="computer-num">{Number(row.power) || 0}</td><td>{str(row.detail) || '-'}</td></tr>)}</tbody>
      </table> : <p className="computer-dim"><U>THIS MONITOR SEES NO MACHINES.</U></p>}
    </div>; }) : <><p><U>NO FACTORY MONITORS.</U></p><p className="computer-dim">No factory monitors stand on this network's cable. Build one on the data cable to see its machines here.</p></>}
    <Prompt><Cmd ui={ui} action="factory_refresh">REFRESH</Cmd><Cmd ui={ui} action="home">HOME</Cmd></Prompt>
  </section>;
}
// ---- The 2013 network programs: Directory, Browser, Market and Registry ----
function Directory({ ui, dir }: { ui: UI; dir: ComputerDirectory }) {
  const hosts = list(dir.hosts), far = hosts.filter(host => !on(host.local)).length;
  return <section aria-label="Directory">
    <Head ui={ui} title="DIRECTORY" />
    <p><U>{`${hosts.length} ${hosts.length === 1 ? 'MACHINE' : 'MACHINES'} IN REACH, ${far} THROUGH A ROUTER.`}</U></p>
    {hosts.length ? <table className="computer-table" aria-label="Machines in reach">
      <thead><tr><Th>HOSTNAME</Th><Th>WHERE</Th><Th>HOSTING</Th></tr></thead>
      <tbody>{hosts.map((host, i) => <tr key={i}>
        <th scope="row">{str(host.hostname) || 'UNNAMED'}{on(host.self) ? <span className="computer-dim"> (this machine)</span> : null}</th>
        <td><U>{on(host.local) ? 'THIS NETWORK' : 'THROUGH A ROUTER'}</U></td>
        <td>{list(host.services).map(str).join(', ') || '-'}</td></tr>)}</tbody>
    </table> : <p className="computer-dim"><U>NO WORKING MACHINES FOUND.</U></p>}
    <p className="computer-dim">What these machines host can be used from here: mail, chat, boards, sites, markets and registries.</p>
    <Prompt><Cmd ui={ui} action="home">HOME</Cmd></Prompt>
  </section>;
}

// A page is plain text with three marks, and every piece of it is drawn as text, never as HTML:
// "# " starts a heading, "* " a list item, and [[PAGE]] or [[HOST/PAGE]] is a link.
function PageLine({ ui, text, site }: { ui: UI; text: string; site: string }) {
  return <>{text.split(/\[\[([^[\]]{1,60})\]\]/).map((part, i) => {
    if (i % 2 === 0) return part;
    const cut = part.indexOf('/'), host = cut > 0 ? part.slice(0, cut).trim() : '', page = (cut > 0 ? part.slice(cut + 1) : part).trim();
    // One press cannot open another machine's page, so a link to another site opens that site.
    if (host && host.toUpperCase() !== site.toUpperCase()) return <Cmd key={i} ui={ui} action="web_open" value={host} label={`OPEN SITE ${host}`} plain link>{host}{page ? `/${page}` : ''}</Cmd>;
    if (!page) return `[[${part}]]`;
    return <Cmd key={i} ui={ui} action="web_page" params={{ page }} label={`OPEN PAGE ${page}`} plain link>{page}</Cmd>;
  })}</>;
}
function Page({ ui, name, body, site }: { ui: UI; name: string; body: string; site: string }) {
  const blocks: ReactNode[] = [];
  let items: ReactNode[] = [];
  const flush = () => { if (items.length) { blocks.push(<ul key={`list${blocks.length}`} className="computer-bullets">{items}</ul>); items = []; } };
  body.split('\n').forEach((raw, i) => {
    const line = raw.replace(/\r$/, '');
    if (line.startsWith('* ')) { items.push(<li key={i}><PageLine ui={ui} text={line.slice(2)} site={site} /></li>); return; }
    flush();
    if (line.startsWith('# ')) blocks.push(<h3 key={i} className="computer-heading"><PageLine ui={ui} text={line.slice(2)} site={site} /></h3>);
    else if (line.trim()) blocks.push(<p key={i}><PageLine ui={ui} text={line} site={site} /></p>);
  });
  flush();
  return <article className="computer-page" aria-label={`Page ${name}`}>{blocks.length ? blocks : <p className="computer-dim"><U>THIS PAGE IS EMPTY.</U></p>}</article>;
}
function Browser({ ui, web }: { ui: UI; web: ComputerWeb }) {
  const sites = list(web.sites).map(str), site = str(web.site), pages = list(web.pages).map(str), page = str(web.page), prefix = str(web.prefix) || 'WWW-';
  const how = <p className="computer-dim">A site's owner writes its pages in Files, as files named {prefix}NAME. {prefix}INDEX opens first.</p>;
  return <section aria-label="Browser">
    <Head ui={ui} title="BROWSER" />
    {site ? <>
      <p className="computer-address"><span className="computer-dim"><U>ADDRESS</U></span> <span>{site}{page ? `/${page}` : ''}</span></p>
      {pages.length ? <p className="computer-prompt" role="group" aria-label={`Pages on ${site}`}><span><U>PAGES</U></span>
        {pages.map((name, i) => <Cmd key={i} ui={ui} action="web_page" params={{ page: name }} current={name === page} plain><Mark on={name === page} />{name}</Cmd>)}</p>
        : <><p><U>THIS SITE HAS NO PAGES YET.</U></p>{how}</>}
      {page && typeof web.body === 'string' ? <Page ui={ui} name={page} body={web.body} site={site} />
        : pages.length ? <p className="computer-dim"><U>CHOOSE A PAGE.</U></p> : null}
      <Prompt><Cmd ui={ui} action="web_back">{page ? 'CLOSE PAGE' : 'LEAVE SITE'}</Cmd><Cmd ui={ui} action="home">HOME</Cmd></Prompt>
    </> : sites.length ? <>
      <p><U>{`${sites.length} WEB ${sites.length === 1 ? 'SITE' : 'SITES'} IN REACH`}</U></p>
      <table className="computer-table" aria-label="Web sites">
        <thead><tr><Th>SITE</Th><Th>COMMANDS</Th></tr></thead>
        <tbody>{sites.map((name, i) => <tr key={i}><th scope="row">{name}</th><td><Cmd ui={ui} action="web_open" value={name} label={`OPEN ${name}`}>OPEN</Cmd></td></tr>)}</tbody>
      </table>
      {how}
      <Prompt><Cmd ui={ui} action="home">HOME</Cmd></Prompt>
    </> : <NoServer ui={ui} none="NO WEB SITES ON THE NETWORK." what="web site">{how}</NoServer>}
  </section>;
}

type AdDraft = { title: string; price: string; body: string };
function AdForm({ ui, say, hold, market, draft, set, submitDraft, close }: Program<{ market: ComputerMarket; draft: AdDraft; set: (draft: AdDraft) => void; submitDraft: SubmitDraft; close: () => void }>) {
  useHold(hold);
  const submit = () => {
    const title = draft.title.trim(), price = draft.price.trim();
    if (!title || !price) return say('A listing needs an item and a price.');
    submitDraft('market_post', { value: 1, title, price, body: draft.body });
  };
  return <>
    <p><U>NEW LISTING</U> <span className="computer-dim">- not listed</span></p>
    <label className="computer-field"><U>ITEM</U> <input type="text" value={draft.title} maxLength={Number(market.max_title) || 40} disabled={!ui.interactive} autoFocus
      onChange={event => set({ ...draft, title: event.target.value })} /></label>
    <label className="computer-field"><U>PRICE</U> <input type="text" value={draft.price} maxLength={40} disabled={!ui.interactive}
      onChange={event => set({ ...draft, price: event.target.value })} /></label>
    <Body ui={ui} label="Listing text" value={draft.body} max={Number(market.max_body) || 600} set={body => set({ ...draft, body })} />
    <p className="computer-dim">Everyone the market reaches can read this, with this machine's hostname as the seller. The trade itself is made in person.</p>
    <Prompt><Cmd ui={ui} disabled={!ui.interactive} onClick={submit}>LIST IT</Cmd><Cmd ui={ui} onClick={close}>DISCARD</Cmd></Prompt>
  </>;
}
function Market({ ui, say, hold, market }: Program<{ market: ComputerMarket }>) {
  const [draft, setDraft] = useState<AdDraft | null>(null);
  const submitDraft = useDraftSubmit(ui, say, /^Listed/i, draft, setDraft);
  const servers = list(market.servers).map(str), ads = list(market.ads), max = Number(market.max_ads) || 40, full = ads.length >= max, moderator = on(market.moderator);
  return <section aria-label="Market">
    <Head ui={ui} title="MARKET" />
    {!servers.length || !market.server ? <NoServer ui={ui} none="NO MARKET ON THE NETWORK." what="market" />
    : draft ? <AdForm ui={ui} say={say} hold={hold} market={market} draft={draft} set={setDraft} submitDraft={submitDraft} close={() => setDraft(null)} />
    : <>
      <Servers ui={ui} label="Markets" action="market_join" servers={servers} current={str(market.server)} />
      <p className="computer-dim"><U>MARKET ON</U> {str(market.server)} - {ads.length} of {max} listings{full ? '. The market is full: no new listings.' : ''}{moderator ? '. This machine is the market: you can remove any listing.' : ''}</p>
      {ads.length ? <table className="computer-table" aria-label="Listings">
        <thead><tr><Th>ITEM</Th><Th>PRICE</Th><Th>SELLER</Th><Th>COMMANDS</Th></tr></thead>
        <tbody>{ads.map((ad, i) => { const title = str(ad.title) || '(no title)', mine = on(ad.mine); return <tr key={`${ad.index}:${i}`}>
          <th scope="row">{title}{str(ad.body) ? <div className="computer-message">{str(ad.body)}</div> : null}</th>
          <td>{str(ad.price)}</td><td>{str(ad.seller)}{mine ? <span className="computer-dim"> (this machine)</span> : null}</td>
          <td>{(mine || moderator) && <Delete ui={ui} action="market_delete" value={Number(ad.index)} name={title} verb="Remove" />}</td></tr>; })}</tbody>
      </table> : <p><U>NO LISTINGS YET.</U></p>}
      <Prompt><Cmd ui={ui} disabled={!ui.interactive || full} onClick={() => { say(''); setDraft({ title: '', price: '', body: '' }); }}>NEW LISTING</Cmd><Cmd ui={ui} action="home">HOME</Cmd></Prompt>
    </>}
  </section>;
}

// index 0 is a new entry; otherwise the entry being amended.
type EntryDraft = { index: number; book: string; id: string; holder: string; notes: string };
function EntryForm({ ui, say, registry, draft, set, submitDraft, close }: { ui: UI; say: Say; registry: ComputerRegistry; draft: EntryDraft; set: (draft: EntryDraft) => void; submitDraft: SubmitDraft; close: () => void }) {
  const max = Number(registry.max_field) || 40;
  const submit = () => {
    const book = draft.book.trim(), id = draft.id.trim();
    if (!book || !id) return say('An entry needs a book and a number or name.');
    submitDraft('registry_save', { value: draft.index, book, id, holder: draft.holder.trim(), notes: draft.notes });
  };
  return <>
    <p><U>{draft.index ? 'AMEND ENTRY' : 'NEW ENTRY'}</U> <span className="computer-dim">- not saved</span></p>
    <label className="computer-field"><U>BOOK</U> <input type="text" value={draft.book} maxLength={max} spellCheck={false} placeholder="PERMITS, PLATES, DEEDS..." disabled={!ui.interactive} autoFocus={!draft.book}
      onChange={event => set({ ...draft, book: event.target.value.toUpperCase() })} /></label>
    <label className="computer-field"><U>NUMBER OR NAME</U> <input type="text" value={draft.id} maxLength={max} disabled={!ui.interactive} autoFocus={!!draft.book}
      onChange={event => set({ ...draft, id: event.target.value })} /></label>
    <label className="computer-field"><U>HOLDER</U> <input type="text" value={draft.holder} maxLength={max} disabled={!ui.interactive}
      onChange={event => set({ ...draft, holder: event.target.value })} /></label>
    <Body ui={ui} label="Entry notes" value={draft.notes} max={Number(registry.max_notes) || 600} set={notes => set({ ...draft, notes })} />
    <p className="computer-dim">Every machine that reaches this registry can read the entry. A new book starts when you name one.</p>
    <Prompt><Cmd ui={ui} disabled={!ui.interactive} onClick={submit}>SAVE ENTRY</Cmd><Cmd ui={ui} onClick={close}>DISCARD</Cmd></Prompt>
  </>;
}
function RegistryBooks({ ui, say, hold, registry }: Program<{ registry: ComputerRegistry }>) {
  // The search box is a place to type, so the command line steps aside for the whole program.
  useHold(hold);
  const [draft, setDraft] = useState<EntryDraft | null>(null);
  const submitDraft = useDraftSubmit(ui, say, /^Entry saved/i, draft, setDraft);
  const servers = list(registry.servers).map(str), books = list(registry.books).map(str), entries = list(registry.entries);
  const book = str(registry.book), query = str(registry.query), clerk = on(registry.clerk), max = Number(registry.max_field) || 40;
  const [text, setText] = useState(query);
  const seen = useRef(query);
  useEffect(() => { if (seen.current !== query) { seen.current = query; setText(query); } }, [query]);
  const search = () => { if (text.trim()) send(ui, say, 'registry_search', { value: 1, query: text.trim() }); };
  const write = (entry: EntryDraft) => { say(''); setDraft(entry); };
  if (draft) return <EntryForm ui={ui} say={say} registry={registry} draft={draft} set={setDraft} submitDraft={submitDraft} close={() => setDraft(null)} />;
  return <>
    <Servers ui={ui} label="Registries" action="registry_join" servers={servers} current={str(registry.server)} />
    <p className="computer-dim"><U>REGISTRY ON</U> {str(registry.server)}. {clerk ? 'This machine is the registry: you can write, amend and strike entries.' : 'Entries are written only at the registry\'s own console.'}</p>
    {books.length ? <p className="computer-prompt" role="group" aria-label="Books"><span><U>BOOKS</U></span>
      {books.map((name, i) => <Cmd key={i} ui={ui} action="registry_book" params={{ book: name }} current={name === book} plain><Mark on={name === book} />{name}</Cmd>)}</p>
      : <p><U>THE REGISTRY HAS NO ENTRIES YET.</U></p>}
    {books.length > 0 && <div className="computer-prompt">
      <label className="computer-field"><U>SEARCH</U> <input type="text" aria-label="Search by number, name or holder" value={text} maxLength={max} disabled={!ui.interactive}
        onChange={event => setText(event.target.value)} onKeyDown={event => { if (isSubmitEnter(event)) search(); }} /></label>
      <Cmd ui={ui} disabled={!ui.interactive || !text.trim()} onClick={search}>SEARCH</Cmd>
      {query && <Cmd ui={ui} action="registry_search" params={{ query: '' }}>CLEAR SEARCH</Cmd>}
    </div>}
    {query ? <p><U>SEARCH:</U> {query} <span className="computer-dim">- {entries.length} found in every book</span></p>
      : book ? <p><U>BOOK:</U> {book} <span className="computer-dim">- {entries.length} {entries.length === 1 ? 'entry' : 'entries'}</span></p>
      : books.length ? <p className="computer-dim"><U>CHOOSE A BOOK, OR SEARCH BY NUMBER, NAME OR HOLDER.</U></p> : null}
    {entries.length > 0 && <table className="computer-table" aria-label="Entries">
      <thead><tr>{query && <Th>BOOK</Th>}<Th>NUMBER OR NAME</Th><Th>HOLDER</Th><Th>NOTES</Th>{clerk && <Th>COMMANDS</Th>}</tr></thead>
      <tbody>{entries.map((entry, i) => { const id = str(entry.id); return <tr key={`${entry.index}:${i}`}>
        {query && <td>{str(entry.book)}</td>}<th scope="row">{id}</th><td>{str(entry.holder) || '-'}</td><td className="computer-notes">{str(entry.notes) || '-'}</td>
        {clerk && <td><Cmd ui={ui} disabled={!ui.interactive} label={`AMEND ${id}`} onClick={() => write({ index: Number(entry.index) || 0, book: str(entry.book), id, holder: str(entry.holder), notes: str(entry.notes) })}>AMEND</Cmd>
          <Delete ui={ui} action="registry_delete" value={Number(entry.index)} name={`${str(entry.book)} ${id}`} verb="Strike" /></td>}</tr>; })}</tbody>
    </table>}
    {(query || book) && !entries.length ? <p><U>NO ENTRIES FOUND.</U></p> : null}
    <Prompt>{clerk && <Cmd ui={ui} disabled={!ui.interactive} onClick={() => write({ index: 0, book, id: '', holder: '', notes: '' })}>NEW ENTRY</Cmd>}<Cmd ui={ui} action="home">HOME</Cmd></Prompt>
  </>;
}
function Registry({ ui, say, hold, registry }: Program<{ registry: ComputerRegistry }>) {
  return <section aria-label="Registry">
    <Head ui={ui} title="REGISTRY" />
    {!list(registry.servers).length || !registry.server ? <NoServer ui={ui} none="NO REGISTRY ON THE NETWORK." what="registry" />
      : <RegistryBooks key={str(registry.server)} ui={ui} say={say} hold={hold} registry={registry} />}
  </section>;
}
// ---- Smart Home: the smart hubs in reach, the chosen hub's devices and a line to type commands on ----
// The hub answers a command in the status line, as it would answer a spoken one.
const HOME_QUICK = ['STATUS', 'LIGHTS ON', 'LIGHTS OFF', 'LOCK UP'];
// What a press does to a device, from its state; the hub itself decides when the "toggle" command arrives.
const deviceVerb = (kind: string, state: string) => kind === 'lock' ? (state === 'locked' ? 'UNLOCK' : 'LOCK') : /^on/.test(state) ? 'SWITCH OFF' : 'SWITCH ON';
function SmartHome({ ui, say, hold, home }: Program<{ home: ComputerSmartHome }>) {
  // The command box is a place to type, so the command line steps aside for the whole program.
  useHold(hold);
  const words = useWords();
  const [text, setText] = useState('');
  const hubs = list(home.hubs), hub = hubs.find(row => str(row.id) === str(home.hub)) ?? hubs[0], devices = list(home.devices);
  const access = str(home.access) || 'guest', resident = access !== 'guest', max = Number(home.max_command) || 200, help = str(home.help);
  const tell = (line: string) => send(ui, say, 'home_command', { value: 1, text: line });
  const speak = () => { const line = text.trim(); if (line && tell(line)) setText(''); };
  if (!hub) return <section aria-label="Smart Home">
    <Head ui={ui} title="SMART HOME" />
    <p><U>NO SMART HUB ON THE NETWORK.</U></p><p className="computer-dim">A working smart hub must stand on data cable that this machine reaches.</p>
    <Prompt><Cmd ui={ui} action="home">HOME</Cmd></Prompt>
  </section>;
  const name = str(hub.name) || 'UNNAMED', owner = str(hub.owner);
  return <section aria-label="Smart Home">
    <Head ui={ui} title="SMART HOME" />
    {hubs.length > 1 && <p className="computer-prompt" role="group" aria-label="Smart hubs"><span><U>HUBS</U></span>
      {hubs.map((row, i) => <Cmd key={i} ui={ui} action="home_hub" value={str(row.id)} current={row === hub} plain><Mark on={row === hub} />{str(row.name) || 'UNNAMED'}</Cmd>)}</p>}
    <p><U>HUB:</U> {name} <span className="computer-dim">- {owner ? `owned by ${owner}` : 'no owner yet'}. You are {access === 'owner' ? 'its owner' : resident ? 'a resident' : 'a guest'}.</span></p>
    {!resident ? <p className="computer-dim">Guests can ask for the status and the time. Only residents and the owner see and switch the devices.</p>
    : devices.length ? <table className="computer-table" aria-label={`Devices on ${name}`}>
      <thead><tr><Th>DEVICE</Th><Th>KIND</Th><Th>STATE</Th><Th>COMMANDS</Th></tr></thead>
      <tbody>{devices.map((device, i) => { const label = str(device.label), verb = deviceVerb(str(device.kind), str(device.state)); return <tr key={`${label}:${i}`}>
        <th scope="row">{label}</th><td><U>{str(device.kind).toUpperCase()}</U></td><td><U>{str(device.state).toUpperCase()}</U></td>
        <td><Cmd ui={ui} disabled={!ui.interactive} label={`${verb} ${label}`} onClick={() => tell(`toggle ${label}`)}>{verb}</Cmd></td></tr>; })}</tbody>
    </table> : <p><U>NO DEVICES PAIRED WITH THIS HUB.</U></p>}
    <p className="computer-prompt" role="group" aria-label="Quick commands"><span><U>QUICK</U></span>
      {HOME_QUICK.filter(line => resident || line === 'STATUS').map(line => <Cmd key={line} ui={ui} disabled={!ui.interactive} onClick={() => tell(line.toLowerCase())}>{line}</Cmd>)}</p>
    <label className="computer-typed"><span aria-hidden="true">TELL&gt;</span><input type="text" aria-label={`Command for ${name}`} placeholder={words('TYPE A COMMAND AND PRESS ENTER')} maxLength={max}
      value={text} disabled={!ui.interactive} onChange={event => setText(event.target.value)} onKeyDown={event => { if (isSubmitEnter(event)) speak(); }} /></label>
    <Prompt><Cmd ui={ui} disabled={!ui.interactive || !text.trim()} onClick={speak}>SEND</Cmd><Cmd ui={ui} action="home">HOME</Cmd></Prompt>
    {help && <p className="computer-dim">{help}</p>}
  </section>;
}
// ---- Crew Manifest and Messenger: the two programs every computer offers while a crew roster runs ----
// A department's colour is drawn only when it is a plain hex colour; its name always stands beside it.
const hex = (value: unknown) => /^#(?:[0-9a-f]{3}|[0-9a-f]{6})$/i.test(str(value)) ? str(value) : undefined;
function Manifest({ ui, departments }: { ui: UI; departments: ComputerManifestDepartment[] }) {
  return <section aria-label="Crew Manifest">
    {!useContext(Desk) && <p>CREW MANIFEST</p>}
    {departments.length ? departments.map((department, d) => {
      const name = str(department.name) || 'UNNAMED', colour = hex(department.colour), all = list(department.crew);
      const head = all.find(row => on(row.head)), crew = all.filter(row => row !== head), title = str(department.head_title) || 'Head';
      return <section key={`${department.id}:${d}`} className="computer-dept" aria-label={name} style={colour ? { borderLeftColor: colour } : undefined}>
        <h3 className="computer-dept-name"><span className="computer-chip" aria-hidden="true" style={colour ? { background: colour } : undefined} />{name}
          <span className="computer-dim">- {all.length} {all.length === 1 ? 'member' : 'members'}</span></h3>
        <ul className="computer-crew">
          <li className={head && !on(head.present) ? 'computer-crew-head computer-dim' : 'computer-crew-head'}>
            {head || department.head ? <span>{str(head?.name ?? department.head)}{head && !on(head.present) && ' (absent)'}</span> : <span className="computer-dim"><U>NO HEAD</U></span>}<span>{title}</span></li>
          {crew.map((row, i) => <li key={`${row.name}:${i}`} className={on(row.present) ? undefined : 'computer-dim'}>
            <span>{str(row.name)}{!on(row.present) && ' (absent)'}</span><span>{str(row.post)}</span></li>)}
        </ul>
      </section>; })
    : <p><U>NO CREW YET.</U></p>}
    <Prompt><Cmd ui={ui} action="home">HOME</Cmd></Prompt>
  </section>;
}
// The message is kept in the window until the server says it went, as a mail draft is.
function MessengerForm({ ui, say, hold, messenger }: Program<{ messenger: ComputerMessenger }>) {
  useHold(hold);
  const contacts = list(messenger.contacts), messages = list(messenger.messages), me = str(messenger.me), max = Number(messenger.max_chars) || 300;
  const [draft, setDraft] = useState<string | null>(null);
  const submitDraft = useDraftSubmit(ui, say, /^Message sent/i, draft, setDraft);
  // Until a name is picked, the form answers whoever wrote or was written to last.
  const [picked, setPicked] = useState('');
  const words = useWords();
  const known = (name: string) => contacts.some(row => str(row.name) === name);
  const last = messages[0] && str(on(messages[0].mine) ? messages[0].to : messages[0].from);
  const offered = [picked, last, str(contacts[0]?.name)].find(name => name && known(name)) ?? '';
  // A message being written keeps the name it was started for; only picking another changes it, and a new message arriving does not.
  const [held, setHeld] = useState<string | null>(null);
  useEffect(() => { if (!draft) setHeld(null); }, [draft]);
  const to = held ?? offered, valid = known(to);
  const write = (text: string) => { if (text && held === null) setHeld(offered); setDraft(text); };
  const pick = (name: string) => { setPicked(name); if (held !== null) setHeld(name); };
  const submit = () => {
    if (!draft?.trim()) return say('Write a message first.');
    if (contacts.length && !valid) return say('Choose who to send it to.');
    submitDraft('messenger_send', { value: 1, to: valid ? to : '', body: draft });
  };
  return <>
    <p className="computer-dim">You are {me}.</p>
    {contacts.length ? <label className="computer-field"><U>TO</U> <select className="computer-select" value={valid ? to : ''} disabled={!ui.interactive} onChange={event => pick(event.target.value)}>
      {!valid && <option value="" disabled>{words('CHOOSE A NAME')}</option>}
      {contacts.map((row, i) => <option key={`${row.name}:${i}`} value={str(row.name)}>{str(row.name)}{row.post ? ` - ${str(row.post)}` : ''}</option>)}</select></label>
    : <p><U>NOBODY ELSE IS IN THE CREW YET.</U></p>}
    <Body ui={ui} label="Message text" value={draft ?? ''} max={max} set={write} />
    <Prompt><Cmd ui={ui} disabled={!ui.interactive} onClick={submit}>SEND</Cmd><Cmd ui={ui} action="home">HOME</Cmd></Prompt>
    {messages.length ? <ul className="computer-msgs" aria-label="Messages">{messages.map((row, i) => { const mine = on(row.mine); return <li key={i} className={mine ? 'computer-msg computer-msg--mine' : 'computer-msg'}>
      <div className="computer-dim"><U>{mine ? 'TO' : 'FROM'}</U> {str(mine ? row.to : row.from)} - {str(row.time)}</div><div>{str(row.text)}</div></li>; })}</ul>
    : <p className="computer-dim"><U>NO MESSAGES YET.</U></p>}
  </>;
}
function Messenger({ ui, say, hold, messenger }: Program<{ messenger: ComputerMessenger }>) {
  return <section aria-label="Messenger">
    {!useContext(Desk) && <p>MESSENGER</p>}
    {messenger.me ? <MessengerForm ui={ui} say={say} hold={hold} messenger={messenger} />
    : <><p>Only crew members can send messages.</p><Prompt><Cmd ui={ui} action="home">HOME</Cmd></Prompt></>}
  </section>;
}
// ---- Uplink: the program a traitor's code opens on this computer in a Station Crew round ----
// Items stand under their category, in the order the server sends them. The category heads its table's first column;
// the phone hides table heads, so there the caption shows it instead. uplink_buy's reply comes back in status.
function Uplink({ ui, uplink }: { ui: UI; uplink: ComputerUplink }) {
  const desk = useContext(Desk), items = list(uplink.items), crystals = Number(uplink.crystals) || 0, unit = crystals === 1 ? 'crystal' : 'crystals';
  const categories = [...new Set(items.map(item => str(item.category) || 'Other'))];
  return <section aria-label="Uplink">
    {!desk && <p>UPLINK</p>}
    <p className="computer-uplink-balance"><strong>{crystals}</strong> {desk ? unit : unit.toUpperCase()}</p>
    {categories.length ? categories.map(category => <table key={category} className="computer-table computer-uplink-items" aria-label={category}>
      <caption>{category}</caption>
      <thead><tr><th scope="col">{category}</th><Th num>COST</Th><Th>COMMANDS</Th></tr></thead>
      <tbody>{items.filter(item => (str(item.category) || 'Other') === category).map((item, i) => { const name = str(item.name) || 'UNNAMED', can = on(item.affordable); return <tr key={`${item.id}:${i}`} className={can ? undefined : 'computer-dim'}>
        <th scope="row">{name}{str(item.desc) ? <div className="computer-message">{str(item.desc)}</div> : null}</th>
        <td className="computer-num">{Number(item.cost) || 0}</td>
        <td><Cmd ui={ui} action="uplink_buy" value={str(item.id)} label={`Buy ${name}`} disabled={!can}>BUY</Cmd></td></tr>; })}</tbody>
    </table>)
    : <p><U>NOTHING FOR SALE.</U></p>}
    <Prompt><Cmd ui={ui} action="uplink_lock">LOCK UPLINK</Cmd><Cmd ui={ui} action="home">HOME</Cmd></Prompt>
  </section>;
}
// The active crew program, or nothing when it is not one of them.
function Crew({ ui, say, hold }: { ui: UI; say: Say; hold: Hold }) {
  const { data } = ui;
  const active = str(data.active);
  if (active === 'manifest' && data.manifest) return <Manifest ui={ui} departments={list(data.manifest)} />;
  if (active === 'messenger' && data.messenger) return <Messenger ui={ui} say={say} hold={hold} messenger={data.messenger} />;
  if (active === 'uplink' && data.uplink) return <Uplink ui={ui} uplink={data.uplink} />;
  return null;
}
// The active network program, the fault that keeps this machine off the network, or nothing when it is not one of them.
function Lan({ ui, say, hold }: { ui: UI; say: Say; hold: Hold }) {
  const { data } = ui;
  const active = str(data.active), fault = str(data.lan?.fault);
  if (!LAN_TITLES[active] || !data.lan) return null;
  if (fault) return <section aria-label={LAN_TITLES[active]}>
    <Head ui={ui} title={LAN_TITLES[active]} />
    <p><U>OFF THE NETWORK.</U> {fault}</p>
    <Prompt><Cmd ui={ui} action="home">HOME</Cmd></Prompt>
  </section>;
  if (active === 'net' && data.net) return <Net ui={ui} say={say} hold={hold} net={data.net} />;
  if (active === 'mail' && data.mail) return <Mail ui={ui} say={say} hold={hold} mail={data.mail} />;
  if (active === 'chat' && data.chat) return <Chat ui={ui} say={say} hold={hold} chat={data.chat} />;
  if (active === 'board' && data.board) return <Board ui={ui} say={say} hold={hold} board={data.board} />;
  if (active === 'factory' && data.factory) return <Factory ui={ui} factory={data.factory} />;
  if (active === 'dir' && data.dir) return <Directory ui={ui} dir={data.dir} />;
  if (active === 'web' && data.web) return <Browser ui={ui} web={data.web} />;
  if (active === 'market' && data.market) return <Market ui={ui} say={say} hold={hold} market={data.market} />;
  if (active === 'registry' && data.registry) return <Registry ui={ui} say={say} hold={hold} registry={data.registry} />;
  if (active === 'smarthome' && data.smarthome) return <SmartHome ui={ui} say={say} hold={hold} home={data.smarthome} />;
  return null;
}
function Hardware({ ui }: { ui: UI }) {
  const { data } = ui;
  const open = on(data.case_open);
  const parts = list(data.hardware), empty = list(data.empty_slots);
  return <section aria-label="Hardware">
    <p><U>HARDWARE</U> <span className="computer-dim">- {str(data.name)}</span></p>
    <p><U>{open ? 'CASE OPEN. Parts can be removed.' : 'CASE CLOSED. Open the case with a screwdriver to remove parts.'}</U></p>
    {parts.length || empty.length ? <table className="computer-table" aria-label="Installed parts">
      <thead><tr><Th>SLOT</Th><Th>PART</Th><Th>DETAIL</Th><Th>{open ? 'COMMANDS' : ''}</Th></tr></thead>
      <tbody>
        {parts.map((part, i) => <tr key={`part${i}`}><th scope="row">{str(part.slot_label) || str(part.slot)}</th><td>{str(part.name)}</td><td>{str(part.detail) || '-'}</td>
          <td>{open && <Cmd ui={ui} action="remove_module" value={Number(part.index)}>REMOVE</Cmd>}</td></tr>)}
        {empty.map((slot, i) => <tr key={`empty${i}`}><th scope="row">{str(slot.slot_label) || str(slot.slot)}</th><td className="computer-dim">(empty)</td><td>-</td><td /></tr>)}
      </tbody>
    </table> : <p><U>NO PARTS FOUND.</U></p>}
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
  const program = files ? <Files ui={ui} files={files} say={setNote} /> : Crew({ ui, say: setNote, hold: setHeld }) ?? Lan({ ui, say: setNote, hold: setHeld });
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
      onKeyDown={event => { if (isSubmitEnter(event)) { run(typed); setTyped(''); } }} /></label>}
  </div>;
}
// ---- The 2013 desktop shell: launcher tiles, one framed program at a time, and a taskbar ----
// Line drawings for the launcher, on a 24px grid; each sits beside the program's name, so none carries meaning alone.
const GLYPHS: Record<string, string> = {
  files: 'M3 7h6l2 2h10v10H3z',
  net: 'M12 7v5M12 12l-6 5M12 12l6 5M10 3h4v4h-4zM3 17h5v4H3zM16 17h5v4h-5z',
  dir: 'M9 6h11M9 12h11M9 18h11M4 6h1M4 12h1M4 18h1',
  mail: 'M3 6h18v12H3zM3 6l9 7 9-7',
  chat: 'M4 5h16v11H11l-4 4v-4H4z',
  board: 'M4 4h16v16H4zM8 9h8M8 13h8M8 17h4',
  web: 'M12 3a9 9 0 1 0 0 18a9 9 0 1 0 0-18M3 12h18M12 3c-4 4-4 14 0 18M12 3c4 4 4 14 0 18',
  market: 'M3 12V4h8l10 10-8 8zM7 8h1',
  registry: 'M5 4h12a2 2 0 0 1 2 2v14H7a2 2 0 0 1-2-2zM9 9h6M9 13h6',
  factory: 'M3 20V10l6 4v-4l6 4V5h6v15z',
  smarthome: 'M3 11l9-8 9 8M5 10v10h14V10M10 20v-6h4v6',
  manifest: 'M3 5h18v14H3zM7 10a2 2 0 1 0 4 0a2 2 0 1 0-4 0M6 16c0-3 6-3 6 0M15 10h3M15 14h3',
  messenger: 'M3 11l18-8-7 18-3-7zM11 14l10-11',
  uplink: 'M12 21v-8M8 9a4 4 0 0 1 8 0M4.5 9a7.5 7.5 0 0 1 15 0M12 9h.01',
  hardware: 'M7 7h10v10H7zM10 3v4M14 3v4M10 17v4M14 17v4M3 10h4M3 14h4M17 10h4M17 14h4',
  window: 'M3 5h18v14H3zM3 9h18',
};
function Glyph({ id }: { id: string }) {
  return <svg className={`computer-glyph computer-glyph--${GLYPHS[id] ? id : 'window'}`} viewBox="0 0 24 24" width="24" height="24" aria-hidden="true" focusable="false">
    <path d={GLYPHS[id] ?? GLYPHS.window} fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" /></svg>;
}
function Frame({ title, icon, onClose, canClose = true, children }: { title: string; icon: string; onClose: () => void; canClose?: boolean; children: ReactNode }) {
  return <div className="computer-window" role="region" aria-label={`${title} window`}>
    <div className="computer-window-bar"><Glyph id={icon} /><span className="computer-title">{title}</span>
      <button type="button" className="computer-close" aria-label={`Close ${title}`} disabled={!canClose} onClick={onClose}>
        <svg viewBox="0 0 16 16" width="16" height="16" aria-hidden="true" focusable="false"><path d="M3 3l10 10M13 3L3 13" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" /></svg></button></div>
    <div className="computer-window-body">{children}</div>
  </div>;
}
function Launcher({ ui }: { ui: UI }) {
  const { data } = ui;
  const programs = list(data.programs);
  return <section className="computer-launcher" aria-label="Programs">
    <p className="computer-brand">{str(data.os_name)} <span>{str(data.os_version)}</span></p>
    {programs.length ? <ul>{programs.map((program, i) => { const ready = on(program.available), id = str(program.id); return <li key={i}>
      <button type="button" className="computer-launch" disabled={!ready || !ui.interactive} onClick={() => ui.act('open_program', { value: id })}>
        <Glyph id={id} /><span className="computer-launch-name">{str(program.name)}</span>
        <span className="computer-launch-desc">{ready ? str(program.desc) : `Not available${program.reason ? `: ${str(program.reason)}` : '.'}`}</span>
      </button></li>; })}</ul> : <p>No programs installed.</p>}
  </section>;
}
// The laptop's battery, from the part in the power slot ("NN% charge").
function Battery({ ui }: { ui: UI }) {
  const part = list(ui.data.hardware).find(row => str(row.slot) === 'power' && /\d+\s*%/.test(str(row.detail)));
  if (!part) return null;
  const level = Math.max(0, Math.min(100, Number(/(\d+)\s*%/.exec(str(part.detail))?.[1]) || 0));
  return <span className="computer-battery"><span className="computer-battery-meter" aria-hidden="true"><span style={{ width: `${level}%` }} /></span>Battery {level}%{level <= 20 ? ' - low' : ''}</span>;
}
function DesktopShell(ui: UI) {
  const { data } = ui;
  const [tab, setTab] = useState(str(data.tab) === 'hardware' ? 'hardware' : 'desk');
  const [note, setNote] = useState('');
  // There is no typed command line to step aside here.
  const hold = useRef<Hold>(() => undefined).current;
  const active = str(data.active);
  const files = active === 'files' && data.files ? data.files : null;
  if (!on(data.powered)) return <div className="computer computer-desktop computer-desktop--off"><p role="status">No power.</p><p className="computer-dim">The machine is switched off, or it has no electricity and no battery charge.</p></div>;
  const title = str(list(data.programs).find(row => str(row.id) === active)?.name) || (PROGRAM_TITLES[active] ? sentence(PROGRAM_TITLES[active]) : active);
  const status = note || str(data.status);
  const program = files ? <Files ui={ui} files={files} say={setNote} /> : Crew({ ui, say: setNote, hold }) ?? Lan({ ui, say: setNote, hold });
  const home = () => { setNote(''); setTab('desk'); if (active) ui.act('home', { value: 1 }); };
  return <Desk.Provider value={true}><div className="computer computer-desktop">
    <div className="computer-desk">
      {tab === 'hardware' && <Frame title="Hardware" icon="hardware" onClose={() => setTab('desk')}><Hardware ui={ui} /></Frame>}
      {/* The program stays in the window behind the Hardware view, so a draft survives a look at the parts. */}
      <div hidden={tab === 'hardware'}>{active
        ? <Frame title={title} icon={active} onClose={home} canClose={ui.interactive}>{program ?? <p>{title} cannot be shown on this screen.</p>}</Frame>
        : <Launcher ui={ui} />}</div>
    </div>
    <p className="computer-status" role="status">{status}</p>
    <nav className="computer-taskbar" aria-label="Taskbar">
      <button type="button" className="computer-task" aria-current={!active && tab === 'desk' ? 'true' : undefined} disabled={!!active && !ui.interactive} onClick={home}><Mark on={!active && tab === 'desk'} />Desktop</button>
      {active && <button type="button" className="computer-task" aria-current={tab === 'desk' ? 'true' : undefined} onClick={() => setTab('desk')}><Mark on={tab === 'desk'} />{title}</button>}
      <button type="button" className="computer-task" aria-current={tab === 'hardware' ? 'true' : undefined} onClick={() => setTab('hardware')}><Mark on={tab === 'hardware'} />Hardware</button>
      <span className="computer-task-gap" />
      <Battery ui={ui} />
      <button type="button" className="computer-task" disabled={!ui.interactive} onClick={() => ui.act('power', { value: 1 })}>Power off</button>
    </nav>
  </div></Desk.Provider>;
}
// ---- The 2026 phone shell: a status bar, a home screen of app icons, one app full screen at a time ----
// It is the desktop's look made narrow: the same program screens, with their tables folded into cards by the stylesheet.
// A phone with a network card sends lan on every screen, so the bar shows its signal; one without sends none.
function Signal({ ui }: { ui: UI }) {
  const lan = ui.data.lan;
  if (!lan) return null;
  const off = !!str(lan.fault);
  return <span className="computer-signal"><svg viewBox="0 0 18 14" width="18" height="14" aria-hidden="true" focusable="false">
    {[0, 1, 2, 3].map(bar => <rect key={bar} x={1 + bar * 4.5} y={10 - bar * 3} width="3" height={3 + bar * 3} fill={off ? 'none' : 'currentColor'} stroke="currentColor" strokeWidth="1" />)}
    {off && <path d="M1 1l16 12" stroke="currentColor" strokeWidth="2" strokeLinecap="round" />}</svg>{off ? 'No signal' : 'Connected'}</span>;
}
// The phone's own charge, in words as well as on the meter.
function Charge({ ui }: { ui: UI }) {
  if (typeof ui.data.battery !== 'number') return null;
  const level = Math.max(0, Math.min(100, Math.round(ui.data.battery)));
  return <span className="computer-battery" aria-label={`Battery ${level}%${level <= 20 ? ' - low' : ''}`}><span className="computer-battery-meter" aria-hidden="true"><span style={{ width: `${level}%` }} /></span>{level}%{level <= 20 ? ' low' : ''}</span>;
}
function AppScreen({ title, icon, onBack, canBack = true, children }: { title: string; icon: string; onBack: () => void; canBack?: boolean; children: ReactNode }) {
  return <div className="computer-app" role="region" aria-label={`${title} app`}>
    <div className="computer-app-bar">
      <button type="button" className="computer-back" aria-label={`Back from ${title}`} disabled={!canBack} onClick={onBack}>
        <svg viewBox="0 0 16 16" width="16" height="16" aria-hidden="true" focusable="false"><path d="M10 3L5 8l5 5" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" /></svg>Back</button>
      <Glyph id={icon} /><span className="computer-title">{title}</span></div>
    <div className="computer-app-body">{children}</div>
  </div>;
}
function MobileShell(ui: UI) {
  const { data } = ui;
  const [tab, setTab] = useState(str(data.tab) === 'hardware' ? 'hardware' : 'apps');
  const [note, setNote] = useState('');
  // There is no typed command line to step aside here.
  const hold = useRef<Hold>(() => undefined).current;
  // A folded table row has no column heads above it, so each cell carries its column's name for the stylesheet to print.
  const view = useRef<HTMLDivElement>(null);
  useEffect(() => {
    for (const table of Array.from(view.current?.querySelectorAll('table.computer-table') ?? [])) {
      const heads = Array.from(table.querySelectorAll('thead th')).map(head => head.textContent ?? '');
      for (const row of Array.from(table.querySelectorAll('tbody tr'))) Array.from(row.children).forEach((cell, i) => {
        if (cell.tagName === 'TD' && heads[i] && cell.getAttribute('data-label') !== heads[i]) cell.setAttribute('data-label', heads[i]);
      });
    }
  });
  const active = str(data.active);
  const files = active === 'files' && data.files ? data.files : null;
  if (!on(data.powered)) return <div className="computer computer-desktop computer-mobile computer-desktop--off"><p role="status">No power.</p><p className="computer-dim">The phone is switched off or its battery is flat.</p></div>;
  const programs = list(data.programs);
  const title = str(programs.find(row => str(row.id) === active)?.name) || (PROGRAM_TITLES[active] ? sentence(PROGRAM_TITLES[active]) : active);
  const status = note || str(data.status);
  const program = files ? <Files ui={ui} files={files} say={setNote} /> : Crew({ ui, say: setNote, hold }) ?? Lan({ ui, say: setNote, hold });
  const home = () => { setNote(''); setTab('apps'); if (active) ui.act('home', { value: 1 }); };
  const atHome = !active && tab === 'apps';
  return <Desk.Provider value={true}><div className="computer computer-desktop computer-mobile">
    <div className="computer-phone-bar"><span className="computer-title">{str(data.os_name)}</span><span className="computer-phone-tray"><Signal ui={ui} /><Charge ui={ui} /></span></div>
    <div className="computer-phone-screen" ref={view}>
      {tab === 'hardware' && <AppScreen title="Parts" icon="hardware" onBack={() => setTab('apps')}><Hardware ui={ui} /></AppScreen>}
      {/* The app stays in the window behind the Parts view, so a draft survives a look at the parts. */}
      <div hidden={tab === 'hardware'}>{active
        ? <AppScreen title={title} icon={active} onBack={home} canBack={ui.interactive}>{program ?? <p>{title} cannot be shown on this screen.</p>}</AppScreen>
        : <section className="computer-apps" aria-label="Apps">
          {programs.length ? <ul>{programs.map((app, i) => { const ready = on(app.available), id = str(app.id), name = str(app.name); return <li key={i}>
            {/* An app that cannot run stays pressable, so the press can say why. */}
            <button type="button" className="computer-app-icon" aria-disabled={ready ? undefined : 'true'} disabled={!ui.interactive}
              onClick={() => ready ? ui.act('open_program', { value: id }) : setNote(`${name} is not available${app.reason ? `: ${str(app.reason)}` : '.'}`)}>
              <Glyph id={id} /><span>{name}</span>{!ready && <span className="computer-app-off">Not available</span>}</button></li>; })}</ul> : <p>No apps installed.</p>}
          <p className="computer-apps-os">{str(data.os_name)} {str(data.os_version)}</p>
        </section>}</div>
    </div>
    <p className="computer-status" role="status">{status}</p>
    <nav className="computer-phone-nav" aria-label="Phone buttons">
      <button type="button" aria-current={atHome ? 'true' : undefined} disabled={!!active && !ui.interactive} onClick={home}><Mark on={atHome} />Home</button>
      <button type="button" aria-current={tab === 'hardware' ? 'true' : undefined} onClick={() => setTab('hardware')}><Mark on={tab === 'hardware'} />Parts</button>
      <button type="button" disabled={!ui.interactive} onClick={() => ui.act('power', { value: 1 })}>Power off</button>
    </nav>
  </div></Desk.Provider>;
}
const shells: Record<string, ComponentType<UI>> = { cli: CliShell, desktop: DesktopShell, mobile: MobileShell };
export function Computer(ui: UI) {
  const Shell = shells[str(ui.data.shell)] ?? CliShell;
  return <Shell {...ui} />;
}
