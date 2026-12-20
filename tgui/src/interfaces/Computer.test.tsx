import React from 'react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { cleanup, fireEvent, screen, within } from '@testing-library/react';
import { render } from '../testing';
import { Computer, PAYLOAD_LIMIT } from './Computer';
import type { ComputerData } from '../data';
import type { ScreenProps } from '../types';
afterEach(cleanup);
const base: ComputerData = {
  name: 'minicomputer', shell: 'cli', os_name: 'Unga OS', os_version: '1969 edition', boot_lines: ['UNGA OS 1969 EDITION', 'MEMORY CHECK OK'], powered: 1, case_open: 0, status: '',
  hardware: [{ index: 3, slot: 'cpu', slot_label: 'Processor', name: 'transistor logic board', detail: 'tier 1', icon: 'cpu_chip' }],
  empty_slots: [{ slot: 'expansion', slot_label: 'Expansion' }],
  programs: [{ id: 'files', name: 'Files', desc: 'Write, read, print and copy text files.', available: 1, reason: '' },
    { id: 'ledger', name: 'Ledger', desc: 'Accounts.', available: 0, reason: 'Needs a tier 2 processor.' }],
  active: '', files: null,
};
const files = (extra: NonNullable<ComputerData['files']> = {}): ComputerData => ({ ...base, active: 'files', files: {
  drive: { name: 'tape drive', used_kb: 1.2, capacity_kb: 16 }, list: [{ index: 1, name: 'NOTES', size_kb: 0.4 }], open: null,
  disk: { name: 'data diskette', used_kb: 0.4, capacity_kb: 4, list: [{ index: 2, name: 'MAP', size_kb: 0.4 }] }, printer: { paper: 12 }, max_chars: 4000, max_name: 24, ...extra } });
const ui = (data: ComputerData = base, interactive = true): ScreenProps<ComputerData> => ({ template: 'computer.tmpl', interactive, act: vi.fn(), data });
function draftReply(props: ScreenProps<ComputerData>, status: string) {
  const id = vi.mocked(props.act).mock.lastCall?.[1]?.draft_id;
  if (typeof id !== 'string') throw new Error('The form did not send a draft ID');
  return { status, draft_reply: { id, status } };
}
const press = (name: string) => fireEvent.click(screen.getByRole('button', { name }));
const type = (line: string) => { const box = screen.getByLabelText('Type a command'); fireEvent.change(box, { target: { value: line } }); fireEvent.keyDown(box, { key: 'Enter' }); };

describe('Computer, command-line shell', () => {
  it('shows the boot lines and programs, and runs one from its command', () => {
    const props = ui(); const { container } = render(<Computer {...props} />);
    expect(screen.getByRole('log').textContent).toContain('MEMORY CHECK OK');
    expect(container.textContent).toContain('FILES - Write, read, print and copy text files.');
    expect(container.textContent).toContain('[NOT AVAILABLE: Needs a tier 2 processor.]');
    expect((screen.getByRole('button', { name: 'RUN LEDGER' }) as HTMLButtonElement).disabled).toBe(true);
    expect(props.act).not.toHaveBeenCalled();
    press('RUN FILES');
    expect(props.act).toHaveBeenCalledWith('open_program', { value: 'files' });
    press('POWER OFF');
    expect(props.act).toHaveBeenLastCalledWith('power', { value: 1 });
  });
  it('accepts typed commands and answers unknown ones in words without calling the server', () => {
    const props = ui(); const { container } = render(<Computer {...props} />);
    type('run files');
    expect(props.act).toHaveBeenCalledWith('open_program', { value: 'files' });
    type('dance');
    expect(screen.getByRole('status').textContent).toBe('* UNKNOWN COMMAND DANCE. TYPE HELP.');
    type('run ledger');
    expect(screen.getByRole('status').textContent).toContain('LEDGER IS NOT AVAILABLE: Needs a tier 2 processor.');
    expect(props.act).toHaveBeenCalledTimes(1);
    type('help');
    expect(container.textContent).toContain('RUN name - start a program');
    type('hardware');
    expect(screen.getByRole('table', { name: 'Installed parts' })).toBeTruthy();
  });
  it('says there is no power and offers nothing to press', () => {
    const { container } = render(<Computer {...ui({ ...base, powered: 0 })} />);
    expect(screen.getByRole('status').textContent).toBe('NO POWER.');
    expect(container.querySelectorAll('button,input,textarea')).toHaveLength(0);
  });
  it('falls back to the command-line shell for a shell it does not know, and copes with an empty snapshot', () => {
    render(<Computer {...ui({ ...base, shell: 'hologram' })} />);
    expect(screen.getByRole('button', { name: 'RUN FILES' })).toBeTruthy();
    cleanup();
    expect(() => render(<Computer {...ui({ powered: 1 })} />)).not.toThrow();
  });
  it('lists parts and empty slots, and offers Remove only with the case open', () => {
    const closed = ui(); const view = render(<Computer {...closed} />);
    press('HARDWARE');
    expect(view.container.textContent).toContain('Open the case with a screwdriver to remove parts');
    expect(view.container.textContent).toContain('Expansion(empty)');
    expect(screen.queryByRole('button', { name: 'REMOVE' })).toBeNull();
    const open = ui({ ...base, case_open: 1 });
    view.rerender(<Computer {...open} />);
    press('REMOVE');
    expect(open.act).toHaveBeenCalledWith('remove_module', { value: 3 });
  });
  it('starts on the Hardware tab when the snapshot asks for it', () => {
    render(<Computer {...ui({ ...base, tab: 'hardware' })} />);
    expect(screen.getByRole('button', { name: '> HARDWARE' }).getAttribute('aria-current')).toBe('true');
  });
  it('sends each file command with the row index', () => {
    const props = ui(files()); render(<Computer {...props} />);
    const send = (name: string, action: string, value: number | string) => { press(name); expect(props.act).toHaveBeenLastCalledWith(action, { value }); };
    send('OPEN', 'open_file', 1); send('PRINT', 'print_file', 1); send('COPY TO DISK', 'copy_to_disk', 1); send('COPY TO DRIVE', 'copy_from_disk', 2);
    send('NEW FILE', 'new_file', 1); send('EJECT DISK', 'eject_disk', 1); send('HOME', 'home', 1);
    expect(screen.getByRole('table', { name: 'Files on the drive' }).textContent).toContain('NOTES0.4 KB');
  });
  it('deletes only after a second press', () => {
    const props = ui(files()); render(<Computer {...props} />);
    fireEvent.click(screen.getAllByRole('button', { name: 'DELETE' })[0]);
    expect(props.act).not.toHaveBeenCalled();
    press('KEEP');
    fireEvent.click(screen.getAllByRole('button', { name: 'DELETE' })[1]);
    press('CONFIRM DELETE');
    expect(props.act).toHaveBeenCalledTimes(1);
    expect(props.act).toHaveBeenCalledWith('delete_disk_file', { value: 2 });
  });
  it('explains missing drive, disk, printer and paper in words', () => {
    const { container, rerender } = render(<Computer {...ui(files({ drive: null, disk: null, printer: null }))} />);
    expect(container.textContent).toContain('NO DRIVE INSTALLED');
    expect(container.textContent).toContain('NO DISK IN THE READER.');
    expect(container.textContent).toContain('NO PRINTER ATTACHED.');
    expect(screen.queryByRole('button', { name: 'NEW FILE' })).toBeNull();
    rerender(<Computer {...ui(files({ printer: { paper: 0 } }))} />);
    expect(container.textContent).toContain('Load paper to print.');
    expect((screen.getByRole('button', { name: 'PRINT' }) as HTMLButtonElement).disabled).toBe(true);
  });
  it('keeps the draft in the window through updates and sends it only on Save', () => {
    const data = files({ open: { index: 1, name: 'NOTES', body: 'first' } });
    const props = ui(data); const view = render(<Computer {...props} />);
    const text = screen.getByLabelText('File text') as HTMLTextAreaElement;
    expect(text.maxLength).toBe(4000);
    expect((screen.getByLabelText('NAME') as HTMLInputElement).maxLength).toBe(24);
    fireEvent.change(text, { target: { value: 'first & second' } });
    expect(props.act).not.toHaveBeenCalled();
    expect(view.container.textContent).toContain('not saved');
    expect((screen.getByRole('button', { name: 'PRINT' }) as HTMLButtonElement).disabled).toBe(true);
    // An unrelated update (the status line) leaves the draft alone.
    view.rerender(<Computer {...props} data={{ ...data, status: 'Printer out of paper.' }} />);
    expect((screen.getByLabelText('File text') as HTMLTextAreaElement).value).toBe('first & second');
    expect(screen.getByRole('status').textContent).toBe('* Printer out of paper.');
    press('SAVE');
    expect(props.act).toHaveBeenCalledTimes(1);
    expect(props.act).toHaveBeenCalledWith('save_file', { value: 1, name: 'NOTES', body: 'first & second' });
    // The server's saved copy replaces the draft once it changes.
    view.rerender(<Computer {...props} data={files({ open: { index: 1, name: 'NOTES', body: 'first &amp; second' } })} />);
    expect((screen.getByLabelText('File text') as HTMLTextAreaElement).value).toBe('first & second');
    expect(view.container.textContent).not.toContain('not saved');
    press('CLOSE');
    expect(props.act).toHaveBeenLastCalledWith('close_file', { value: 1 });
  });
  it('saves a new file as index 0 and refuses a nameless or oversized one with a message', () => {
    const props = ui(files({ open: { index: 0, name: '', body: '' } })); render(<Computer {...props} />);
    fireEvent.change(screen.getByLabelText('File text'), { target: { value: 'hello' } });
    press('SAVE');
    expect(props.act).not.toHaveBeenCalled();
    expect(screen.getByRole('status').textContent).toContain('Give the file a name');
    fireEvent.change(screen.getByLabelText('NAME'), { target: { value: ' LOG ' } });
    press('SAVE');
    expect(props.act).toHaveBeenCalledWith('save_file', { value: 0, name: 'LOG', body: 'hello' });
    fireEvent.change(screen.getByLabelText('File text'), { target: { value: '日'.repeat(PAYLOAD_LIMIT / 3) } });
    press('SAVE');
    expect(props.act).toHaveBeenCalledTimes(1);
    expect(screen.getByRole('status').textContent).toContain('too long to send');
    expect(screen.queryByRole('button', { name: 'PRINT' })).toBeNull();
  });
  it('disables server commands when the window is read-only', () => {
    const props = ui(files(), false); render(<Computer {...props} />);
    for (const name of ['OPEN', 'NEW FILE', 'HOME', 'POWER OFF']) expect((screen.getByRole('button', { name }) as HTMLButtonElement).disabled).toBe(true);
    expect(props.act).not.toHaveBeenCalled();
  });
  it('keeps a file draft while the Hardware view is looked at', () => {
    const props = ui(files({ open: { index: 1, name: 'NOTES', body: 'first' } })); render(<Computer {...props} />);
    fireEvent.change(screen.getByLabelText('File text'), { target: { value: 'second' } });
    press('HARDWARE'); press('TERMINAL');
    expect((screen.getByLabelText('File text') as HTMLTextAreaElement).value).toBe('second');
  });
});

const lan = (active: string, extra: ComputerData = {}): ComputerData => ({ ...base, active, lan: { hostname: 'HARBOUR-1', address: 2, fault: '' }, ...extra });
const net: NonNullable<ComputerData['net']> = {
  hosts: [{ address: 1, hostname: 'TOWNHALL', services: ['chat server', 'bulletin board'], self: 0 }, { address: 2, hostname: 'HARBOUR-1', services: [], self: 1 }],
  machines: 2, capacity: 8, max_name: 16,
  services: [{ id: 'mail', name: 'mail server', on: 1, verified: 0, reason: '' }, { id: 'chat', name: 'chat server', on: 0, verified: 1, reason: '' },
    { id: 'board', name: 'bulletin board', on: 0, verified: 1, reason: 'Needs a storage drive.' }],
};
const mail = (extra: NonNullable<ComputerData['mail']> = {}): NonNullable<ComputerData['mail']> => ({ servers: ['POST'], open: null, max_subject: 40, max_body: 1000,
  inbox: [{ server: 'POST', index: 4, from: 'TOWNHALL', subject: 'Grain tally', unread: 1 }, { server: 'POST', index: 2, from: 'MILL', subject: 'Flour', unread: 0 }], ...extra });
const board = (extra: NonNullable<ComputerData['board']> = {}): NonNullable<ComputerData['board']> => ({ servers: ['TOWNHALL'], server: 'TOWNHALL', thread: '', posts: null, moderator: 0,
  max_threads: 20, max_body: 600, threads: [{ title: 'Harbour rota', posts: 2, last: 'MILL' }], ...extra });
const thread = { thread: 'Harbour rota', posts: [{ index: 3, author: 'HARBOUR-1', body: 'Two more hands.' }, { index: 5, author: 'MILL', body: 'I can.' }] };
const set = (label: string, value: string) => fireEvent.change(screen.getByLabelText(label), { target: { value } });
const button = (name: string) => screen.getByRole('button', { name }) as HTMLButtonElement;

describe('Computer, network programs', () => {
  it('shows the fault in words with only Home when the machine is off the network', () => {
    for (const active of ['net', 'mail', 'chat', 'board', 'factory']) {
      const props = ui(lan(active, { lan: { hostname: 'HARBOUR-1', address: 0, fault: 'It is not standing on data cable.' } }));
      const { container } = render(<Computer {...props} />);
      expect(container.textContent).toContain('OFF THE NETWORK. It is not standing on data cable.');
      press('HOME');
      expect(props.act).toHaveBeenCalledWith('home', { value: 1 });
      cleanup();
    }
  });
  it('still says a program it does not know cannot be shown', () => {
    const { container } = render(<Computer {...ui({ ...base, active: 'ledger' })} />);
    expect(container.textContent).toContain('LEDGER cannot be shown on this screen.');
    cleanup();
    expect(() => render(<Computer {...ui(lan('mail'))} />)).not.toThrow();
  });
  it('lists the machines and services, and starts and stops a service by its id', () => {
    const props = ui(lan('net', { net })); const { container } = render(<Computer {...props} />);
    expect(container.textContent).toContain('NETWORK - HARBOUR-1, address 2');
    expect(container.textContent).toContain('2 MACHINES CONNECTED, ROOM FOR 8.');
    const machines = screen.getByRole('table', { name: 'Machines on the network' }).textContent;
    expect(machines).toContain('1TOWNHALLchat server, bulletin board');
    expect(machines).toContain('HARBOUR-1 (this machine)-');
    const services = screen.getByRole('table', { name: 'Services this machine can host' }).textContent;
    expect(services).toContain('mail serverRUNNING');
    expect(services).toContain('chat serverNeeds a Discord-verified account.STOPPED');
    expect(services).toContain('CANNOT HOST: Needs a storage drive.');
    expect(button('START BULLETIN BOARD').disabled).toBe(true);
    press('STOP MAIL SERVER');
    expect(props.act).toHaveBeenLastCalledWith('net_service', { value: 'mail' });
    press('START CHAT SERVER');
    expect(props.act).toHaveBeenLastCalledWith('net_service', { value: 'chat' });
  });
  it('renames the machine from a form that replaces the typed command line', () => {
    const props = ui(lan('net', { net })); render(<Computer {...props} />);
    expect(screen.getByLabelText('Type a command')).toBeTruthy();
    press('RENAME');
    expect(screen.queryByLabelText('Type a command')).toBeNull();
    const box = screen.getByLabelText('HOSTNAME') as HTMLInputElement;
    expect(box.value).toBe('HARBOUR-1');
    expect(box.maxLength).toBe(16);
    set('HOSTNAME', 'd');
    press('SET NAME');
    expect(props.act).not.toHaveBeenCalled();
    expect(screen.getByRole('status').textContent).toContain('at least two letters or digits');
    set('HOSTNAME', 'dock 2_b-x');
    expect(box.value).toBe('DOCK2B-X');
    press('SET NAME');
    expect(props.act).toHaveBeenCalledWith('net_rename', { value: 1, name: 'DOCK2B-X' });
    expect(screen.getByLabelText('Type a command')).toBeTruthy();
  });
  it('says there is no mail server and how to get one', () => {
    const { container } = render(<Computer {...ui(lan('mail', { mail: mail({ servers: [], inbox: [] }) }))} />);
    expect(container.textContent).toContain('NO MAIL SERVER ON THE NETWORK.');
    expect(container.textContent).toContain('run NETWORK');
    expect(screen.queryByRole('button', { name: 'WRITE' })).toBeNull();
    expect(button('HOME')).toBeTruthy();
  });
  it('lists the inbox with unread mail marked in words, and opens and deletes with the row and its server', () => {
    const props = ui(lan('mail', { mail: mail() })); render(<Computer {...props} />);
    const inbox = screen.getByRole('table', { name: 'Inbox' }).textContent;
    expect(inbox).toContain('NEWTOWNHALLGrain tally');
    expect(inbox).toContain('READMILLFlour');
    press('READ Grain tally');
    expect(props.act).toHaveBeenLastCalledWith('mail_open', { value: 4, server: 'POST' });
    fireEvent.click(screen.getAllByRole('button', { name: 'DELETE' })[1]);
    expect(props.act).toHaveBeenCalledTimes(1);
    press('CONFIRM DELETE');
    expect(props.act).toHaveBeenLastCalledWith('mail_delete', { value: 2, server: 'POST' });
  });
  it('shows an open message and replies to its sender on the same server', () => {
    const props = ui(lan('mail', { mail: mail({ open: { server: 'POST', index: 4, from: 'TOWNHALL', to: 'HARBOUR-1', subject: 'Grain tally', body: 'Count the east store.\nToday.' } }) }));
    const { container } = render(<Computer {...props} />);
    expect(container.querySelector('.computer-message')?.textContent).toBe('Count the east store.\nToday.');
    expect(container.textContent).toContain('TOHARBOUR-1@POST');
    press('CLOSE');
    expect(props.act).toHaveBeenLastCalledWith('mail_close', { value: 1 });
    press('REPLY');
    expect((screen.getByLabelText('TO') as HTMLInputElement).value).toBe('TOWNHALL@POST');
    expect((screen.getByLabelText('SUBJECT') as HTMLInputElement).value).toBe('RE: Grain tally');
  });
  it('keeps a mail draft in the window, sends it once, and clears it only when the server says it went', () => {
    const data = lan('mail', { mail: mail() });
    const props = ui(data); const view = render(<Computer {...props} />);
    press('WRITE');
    expect(screen.queryByLabelText('Type a command')).toBeNull();
    expect((screen.getByLabelText('SUBJECT') as HTMLInputElement).maxLength).toBe(40);
    expect((screen.getByLabelText('Mail text') as HTMLTextAreaElement).maxLength).toBe(1000);
    press('SEND');
    expect(screen.getByRole('status').textContent).toContain('Address the mail to a hostname.');
    set('TO', 'mill@post');
    press('SEND');
    expect(screen.getByRole('status').textContent).toContain('Write something first.');
    set('SUBJECT', ' Cart ');
    set('Mail text', 'Noon at the dock.');
    // An update from the network (new mail arriving) leaves the draft alone.
    view.rerender(<Computer {...props} data={{ ...data, mail: mail({ inbox: [] }) }} />);
    expect(props.act).not.toHaveBeenCalled();
    press('SEND');
    expect(props.act).toHaveBeenCalledTimes(1);
    expect(props.act).toHaveBeenCalledWith('mail_send', { draft_id: expect.any(String), value: 1, to: 'MILL@POST', subject: 'Cart', body: 'Noon at the dock.' });
    // Refused: the draft stays to be corrected.
    view.rerender(<Computer {...props} data={{ ...data, ...draftReply(props, 'No mail server by that name.') }} />);
    expect((screen.getByLabelText('Mail text') as HTMLTextAreaElement).value).toBe('Noon at the dock.');
    expect(screen.getByRole('status').textContent).toBe('* No mail server by that name.');
    press('SEND');
    view.rerender(<Computer {...props} data={{ ...data, ...draftReply(props, 'Mail sent to MILL@POST.') }} />);
    expect(screen.queryByLabelText('Mail text')).toBeNull();
    expect(screen.getByRole('table', { name: 'Inbox' })).toBeTruthy();
    press('WRITE');
    expect((screen.getByLabelText('Mail text') as HTMLTextAreaElement).value).toBe('');
    set('TO', 'MILL');
    set('Mail text', '日'.repeat(PAYLOAD_LIMIT / 3));
    press('SEND');
    expect(props.act).toHaveBeenCalledTimes(2);
    expect(screen.getByRole('status').textContent).toContain('too long to send');
    press('DISCARD');
    expect(screen.getByLabelText('Type a command')).toBeTruthy();
  });
  it('preserves mail edits made while the previous message is being sent', () => {
    const data = lan('mail', { mail: mail() });
    const props = ui(data);
    const view = render(<Computer {...props} />);
    press('WRITE');
    set('TO', 'MILL');
    set('Mail text', 'Cart leaves at noon.');
    press('SEND');
    set('Mail text', 'Cart leaves at noon. Second trip at one.');
    view.rerender(<Computer {...props} data={{ ...data, ...draftReply(props, 'Mail sent to MILL@POST.') }} />);
    expect(props.act).toHaveBeenCalledTimes(1);
    expect((screen.getByLabelText('Mail text') as HTMLTextAreaElement).value).toBe('Cart leaves at noon. Second trip at one.');
  });
  it('matches replies to overlapping mail submissions even across unrelated snapshots', () => {
    const data = lan('mail', { mail: mail() });
    const props = ui(data);
    const view = render(<Computer {...props} />);
    press('WRITE');
    set('TO', 'MILL');
    set('Mail text', 'First message');
    press('SEND');
    const first = draftReply(props, 'Mail sent to MILL@POST.');
    set('TO', 'UNKNOWN');
    set('Mail text', 'Second message');
    press('SEND');
    const refused = draftReply(props, 'No mail server by that name.');
    expect(first.draft_reply.id).not.toBe(refused.draft_reply.id);
    for (const snapshot of [{ status: first.status }, first, refused]) {
      view.rerender(<Computer {...props} data={{ ...data, ...snapshot }} />);
      expect((screen.getByLabelText('Mail text') as HTMLTextAreaElement).value).toBe('Second message');
    }
    set('TO', 'MILL');
    press('SEND');
    const retry = draftReply(props, first.status);
    view.rerender(<Computer {...props} data={{ ...data, ...first }} />);
    expect(screen.getByLabelText('Mail text')).toBeTruthy();
    view.rerender(<Computer {...props} data={{ ...data, ...retry }} />);
    expect(screen.queryByLabelText('Mail text')).toBeNull();
  });
  it('shows the chat lines, sends a typed line on Enter and switches server', () => {
    const chat = { servers: ['TOWNHALL', 'MILL'], server: 'TOWNHALL', lines: ['TOWNHALL: up.', 'MILL: Flour: twelve sacks'], max_line: 200 };
    const props = ui(lan('chat', { chat })); const view = render(<Computer {...props} />);
    const log = screen.getByRole('log', { name: 'Chat lines' });
    expect(log.textContent).toBe('TOWNHALL: up.MILL: Flour: twelve sacks');
    expect(screen.queryByLabelText('Type a command')).toBeNull();
    const box = screen.getByLabelText('Say in chat') as HTMLInputElement;
    expect(box.maxLength).toBe(200);
    fireEvent.keyDown(box, { key: 'Enter' });
    expect(props.act).not.toHaveBeenCalled();
    expect(button('SEND').disabled).toBe(true);
    // Confirming an IME candidate uses Enter while the line is still being composed.
    fireEvent.change(box, { target: { value: 'Cart at に' } });
    fireEvent.keyDown(box, { key: 'Enter', isComposing: true });
    expect(props.act).not.toHaveBeenCalled();
    expect(box.value).toBe('Cart at に');
    fireEvent.change(box, { target: { value: ' Cart at noon ' } });
    fireEvent.keyDown(box, { key: 'Enter' });
    expect(props.act).toHaveBeenCalledWith('chat_send', { value: 1, text: 'Cart at noon' });
    expect(box.value).toBe('');
    expect(button('> TOWNHALL').getAttribute('aria-current')).toBe('true');
    press('MILL');
    expect(props.act).toHaveBeenLastCalledWith('chat_join', { value: 'MILL' });
    // Scrolls to the newest line when one arrives.
    Object.defineProperty(log, 'scrollHeight', { configurable: true, value: 500 });
    view.rerender(<Computer {...props} data={lan('chat', { chat: { ...chat, lines: [...chat.lines, 'HARBOUR-1: Cart at noon'] } })} />);
    expect(log.scrollTop).toBe(500);
    view.rerender(<Computer {...props} data={lan('chat', { chat: { servers: [], server: '', lines: [], max_line: 200 } })} />);
    expect(view.container.textContent).toContain('NO CHAT SERVER ON THE NETWORK.');
    expect(screen.getByLabelText('Type a command')).toBeTruthy();
  });
  it('lists board threads, opens one by its title and starts a new thread', () => {
    const data = lan('board', { board: board() });
    const props = ui(data); const view = render(<Computer {...props} />);
    expect(screen.getByRole('table', { name: 'Threads' }).textContent).toContain('Harbour rota2MILL');
    expect(view.container.textContent).toContain('1 of 20 threads');
    press('OPEN Harbour rota');
    expect(props.act).toHaveBeenLastCalledWith('board_thread', { value: 1, title: 'Harbour rota' });
    press('NEW THREAD');
    set('Post text', 'Found on the quay.');
    press('POST');
    expect(props.act).toHaveBeenCalledTimes(1);
    expect(screen.getByRole('status').textContent).toContain('A post needs a thread title and some text.');
    set('TITLE', 'Lost key');
    press('POST');
    expect(props.act).toHaveBeenLastCalledWith('board_post', { draft_id: expect.any(String), value: 1, title: 'Lost key', body: 'Found on the quay.' });
    view.rerender(<Computer {...props} data={{ ...data, ...draftReply(props, 'Posted.'), board: board({ thread: 'Lost key', posts: [{ index: 9, author: 'HARBOUR-1', body: 'Found on the quay.' }] }) }} />);
    expect(screen.queryByLabelText('Post text')).toBeNull();
    expect(screen.getByRole('list', { name: 'Posts in Lost key' }).textContent).toContain('1. HARBOUR-1 wrote:Found on the quay.');
    view.rerender(<Computer {...props} data={lan('board', { board: board({ max_threads: 1 }) })} />);
    expect(button('NEW THREAD').disabled).toBe(true);
    expect(view.container.textContent).toContain('The board is full');
    view.rerender(<Computer {...props} data={lan('board', { board: board({ servers: [], server: '', threads: [] }) })} />);
    expect(view.container.textContent).toContain('NO BULLETIN BOARD ON THE NETWORK.');
  });
  it('replies in an open thread and goes back', () => {
    const props = ui(lan('board', { board: board(thread) })); render(<Computer {...props} />);
    expect(screen.queryByRole('button', { name: 'REMOVE' })).toBeNull();
    press('REPLY');
    expect(screen.queryByLabelText('TITLE')).toBeNull();
    set('Post text', 'Me too.');
    press('POST');
    expect(props.act).toHaveBeenCalledWith('board_post', { draft_id: expect.any(String), value: 1, title: 'Harbour rota', body: 'Me too.' });
    press('DISCARD');
    press('BACK');
    expect(props.act).toHaveBeenLastCalledWith('board_back', { value: 1 });
  });
  it('offers Remove on posts only on the board machine, and removes after a second press', () => {
    const props = ui(lan('board', { board: board({ ...thread, moderator: 1 }) })); const { container } = render(<Computer {...props} />);
    expect(container.textContent).toContain('This machine is the board');
    fireEvent.click(screen.getAllByRole('button', { name: 'REMOVE' })[1]);
    expect(props.act).not.toHaveBeenCalled();
    expect(screen.getByRole('group', { name: 'Remove post 2 by MILL?' })).toBeTruthy();
    press('CONFIRM REMOVE');
    expect(props.act).toHaveBeenCalledTimes(1);
    expect(props.act).toHaveBeenCalledWith('board_delete', { value: 5 });
  });
  it('shows each factory monitor as a table and refreshes on command', () => {
    const factory = { monitors: [{ where: '41, 87', rows: [{ name: 'smelter', state: 'starved', rate: 0, power: 0.4, detail: 'waiting for ore' }, { name: 'press', state: 'working', rate: 6, power: 2, detail: '' }] }, { where: '44, 87', rows: [] }] };
    const props = ui(lan('factory', { factory })); const view = render(<Computer {...props} />);
    const table = screen.getByRole('table', { name: 'Machines seen by the monitor at 41, 87' }).textContent;
    expect(table).toContain('smelterSTARVED00.4waiting for ore');
    expect(table).toContain('pressWORKING62-');
    expect(view.container.textContent).toContain('THIS MONITOR SEES NO MACHINES.');
    press('REFRESH');
    expect(props.act).toHaveBeenLastCalledWith('factory_refresh', { value: 1 });
    view.rerender(<Computer {...props} data={lan('factory', { factory: { monitors: [] } })} />);
    expect(view.container.textContent).toContain("No factory monitors stand on this network's cable.");
    press('HOME');
    expect(props.act).toHaveBeenLastCalledWith('home', { value: 1 });
  });
  it('disables network commands when the window is read-only', () => {
    const props = ui(lan('mail', { mail: mail() }), false); render(<Computer {...props} />);
    for (const name of ['READ Flour', 'WRITE', 'HOME']) expect(button(name).disabled).toBe(true);
    fireEvent.click(screen.getAllByRole('button', { name: 'DELETE' })[0]);
    expect(props.act).not.toHaveBeenCalled();
  });
});

const desktop: ComputerData = { ...base, name: 'desktop computer', shell: 'desktop', os_name: 'Unga OS 94', os_version: '2013 edition',
  programs: [...base.programs!, { id: 'registry', name: 'Registry', desc: 'Look up permits.', available: 1, reason: '' }] };
const deskLan = (active: string, extra: ComputerData = {}): ComputerData => ({ ...desktop, active, lan: { hostname: 'QUAY-OFFICE', address: 3, fault: '' }, ...extra });
const cliLan = (active: string, extra: ComputerData = {}): ComputerData => ({ ...base, active, lan: { hostname: 'HARBOUR-1', address: 2, fault: '' }, ...extra });
describe('Computer, desktop shell', () => {
  it('shows launcher tiles in sentence case, says why one is unavailable and opens a program', () => {
    const props = ui(desktop); const { container } = render(<Computer {...props} />);
    expect(container.querySelector('.computer-desktop')).toBeTruthy();
    expect(screen.queryByLabelText('Type a command')).toBeNull();
    expect(container.textContent).toContain('Unga OS 94');
    const ledger = screen.getByRole('button', { name: /^Ledger/ }) as HTMLButtonElement;
    expect(ledger.disabled).toBe(true);
    expect(ledger.textContent).toContain('Not available: Needs a tier 2 processor.');
    fireEvent.click(screen.getByRole('button', { name: /^Files/ }));
    expect(props.act).toHaveBeenCalledWith('open_program', { value: 'files' });
    expect(screen.getByRole('button', { name: /Desktop$/ }).getAttribute('aria-current')).toBe('true');
    press('Power off');
    expect(props.act).toHaveBeenLastCalledWith('power', { value: 1 });
  });
  it('frames one program, names it in the taskbar and closes it from the window or the Desktop button', () => {
    const props = ui(files({})); props.data = { ...props.data, shell: 'desktop' };
    const { container } = render(<Computer {...props} />);
    expect(screen.getByRole('region', { name: 'Files window' })).toBeTruthy();
    expect(within(screen.getByRole('navigation', { name: 'Taskbar' })).getByRole('button', { name: /Files$/ }).getAttribute('aria-current')).toBe('true');
    // The same screen as the command line, in sentence case and without its HOME command.
    expect(container.textContent).toContain('Printer ready - 12 sheets of paper');
    expect(screen.queryByRole('button', { name: /^home$/i })).toBeNull();
    press('Copy to disk');
    expect(props.act).toHaveBeenLastCalledWith('copy_to_disk', { value: 1 });
    press('Close Files');
    expect(props.act).toHaveBeenLastCalledWith('home', { value: 1 });
    press('Desktop');
    expect(props.act).toHaveBeenCalledTimes(3);
  });
  it('keeps a file draft behind the Hardware window and sends it only on Save', () => {
    const props = ui({ ...files({ open: { index: 1, name: 'NOTES', body: 'old' } }), shell: 'desktop', case_open: 1 });
    render(<Computer {...props} />);
    fireEvent.change(screen.getByLabelText('File text'), { target: { value: 'new text' } });
    press('Hardware');
    expect(screen.getByRole('region', { name: 'Hardware window' })).toBeTruthy();
    expect(screen.getByRole('table', { name: 'Installed parts' })).toBeTruthy();
    press('Remove');
    expect(props.act).toHaveBeenLastCalledWith('remove_module', { value: 3 });
    press('Close Hardware');
    expect((screen.getByLabelText('File text') as HTMLTextAreaElement).value).toBe('new text');
    press('Save');
    expect(props.act).toHaveBeenLastCalledWith('save_file', { value: 1, name: 'NOTES', body: 'new text' });
  });
  it('refuses an oversized save with a message in the status line', () => {
    const props = ui({ ...files({ open: { index: 1, name: 'NOTES', body: '' } }), shell: 'desktop' });
    render(<Computer {...props} />);
    fireEvent.change(screen.getByLabelText('File text'), { target: { value: 'x'.repeat(PAYLOAD_LIMIT + 1) } });
    press('Save');
    expect(props.act).not.toHaveBeenCalled();
    expect(screen.getByRole('status').textContent).toContain('too long to send');
  });
  it('shows the server status, the laptop battery in words, and nothing to press without power', () => {
    const laptop: ComputerData = { ...desktop, status: 'Running FILES.', hardware: [...base.hardware!, { index: 4, slot: 'power', slot_label: 'Battery', name: 'laptop battery', detail: '15% charge' }] };
    const { container } = render(<Computer {...ui(laptop)} />);
    expect(screen.getByRole('status').textContent).toBe('Running FILES.');
    expect(container.querySelector('.computer-battery')!.textContent).toBe('Battery 15% - low');
    cleanup();
    render(<Computer {...ui(desktop)} />);
    expect(document.querySelector('.computer-battery')).toBeNull();
    cleanup();
    const off = render(<Computer {...ui({ ...desktop, powered: 0 })} />);
    expect(screen.getByRole('status').textContent).toBe('No power.');
    expect(off.container.querySelectorAll('button,input,textarea')).toHaveLength(0);
  });
  it('shows a network fault and disables server commands when read-only', () => {
    render(<Computer {...ui({ ...desktop, active: 'registry', lan: { hostname: 'QUAY-OFFICE', address: 0, fault: 'It is not standing on data cable.' } })} />);
    expect(screen.getByRole('region', { name: 'Registry window' }).textContent).toContain('Off the network. It is not standing on data cable.');
    cleanup();
    render(<Computer {...ui(desktop, false)} />);
    expect((screen.getByRole('button', { name: /^Files/ }) as HTMLButtonElement).disabled).toBe(true);
    expect((screen.getByRole('button', { name: 'Power off' }) as HTMLButtonElement).disabled).toBe(true);
    expect((screen.getByRole('button', { name: 'Hardware' }) as HTMLButtonElement).disabled).toBe(false);
  });
});

describe('Computer, 2013 network programs', () => {
  const hosts = [{ hostname: 'QUAY-OFFICE', services: [], local: 1 as const, self: 1 as const }, { hostname: 'TOWNHALL', services: ['bulletin board', 'registry'], local: 0 as const, self: 0 as const }];
  it('lists every machine in reach and says which are through a router, in both shells', () => {
    const props = ui(deskLan('dir', { dir: { hosts } })); const { container } = render(<Computer {...props} />);
    expect(container.textContent).toContain('2 machines in reach, 1 through a router.');
    const rows = screen.getAllByRole('row');
    expect(rows[1].textContent).toBe('QUAY-OFFICE (this machine)This network-');
    expect(rows[2].textContent).toBe('TOWNHALLThrough a routerbulletin board, registry');
    cleanup();
    const cli = ui(cliLan('dir', { dir: { hosts } })); const second = render(<Computer {...cli} />);
    expect(second.container.textContent).toContain('2 MACHINES IN REACH, 1 THROUGH A ROUTER.');
    expect(screen.getAllByRole('row')[2].textContent).toContain('THROUGH A ROUTER');
    press('HOME');
    expect(cli.act).toHaveBeenCalledWith('home', { value: 1 });
  });
  const web = (extra: NonNullable<ComputerData['web']> = {}): ComputerData => deskLan('web', { web: { sites: ['MILL', 'TOWNHALL'], site: '', pages: null, page: '', body: null, prefix: 'WWW-', ...extra } });
  it('lists the web sites, opens one by hostname and says how sites are written when there is none', () => {
    const props = ui(web()); render(<Computer {...props} />);
    press('OPEN TOWNHALL');
    expect(props.act).toHaveBeenCalledWith('web_open', { value: 'TOWNHALL' });
    cleanup();
    const { container } = render(<Computer {...ui(web({ sites: [] }))} />);
    expect(container.textContent).toContain('No web sites on the network.');
    expect(container.textContent).toContain('files named WWW-NAME. WWW-INDEX opens first.');
    cleanup();
    const empty = render(<Computer {...ui(web({ site: 'MILL', pages: [] }))} />);
    expect(empty.container.textContent).toContain('This site has no pages yet.');
    expect(empty.container.textContent).toContain('files named WWW-NAME');
  });
  it('draws a page as text with headings, bullets and links, and never as HTML', () => {
    const body = '# Mill <b>prices</b>\nFlour today, see [[PRICES]] or [[TOWNHALL/FEES]] and [[MILL/HOURS]].\n* first <img src=x onerror=alert(1)>\n* second\n\nplain [[ not a link ]] [[]]';
    const props = ui(web({ site: 'MILL', pages: ['INDEX', 'PRICES', 'HOURS'], page: 'INDEX', body }));
    const { container } = render(<Computer {...props} />);
    const page = screen.getByRole('article', { name: 'Page INDEX' });
    expect(page.querySelector('h3')!.textContent).toBe('Mill <b>prices</b>');
    expect(page.querySelectorAll('b,img,script,a')).toHaveLength(0);
    expect([...page.querySelectorAll('li')].map(li => li.textContent)).toEqual(['first <img src=x onerror=alert(1)>', 'second']);
    expect(container.textContent).toContain('MILL/INDEX');
    press('OPEN PAGE PRICES');
    expect(props.act).toHaveBeenLastCalledWith('web_page', { value: 1, page: 'PRICES' });
    // A link to this site by its own hostname opens the page; one to another site can only open that site.
    press('OPEN PAGE HOURS');
    expect(props.act).toHaveBeenLastCalledWith('web_page', { value: 1, page: 'HOURS' });
    press('OPEN SITE TOWNHALL');
    expect(props.act).toHaveBeenLastCalledWith('web_open', { value: 'TOWNHALL' });
    expect(screen.getByRole('button', { name: /INDEX$/ }).getAttribute('aria-current')).toBe('true');
    fireEvent.click(screen.getByRole('group', { name: 'Pages on MILL' }).querySelectorAll('button')[1]);
    expect(props.act).toHaveBeenLastCalledWith('web_page', { value: 1, page: 'PRICES' });
    press('Close page');
    expect(props.act).toHaveBeenLastCalledWith('web_back', { value: 1 });
  });
  const ads = [{ index: 3, title: 'Twelve sacks of flour', price: '4 silver', seller: 'MILL', body: 'East bank.', mine: 0 as const }, { index: 5, title: 'Rope', price: '2 silver', seller: 'QUAY-OFFICE', body: '', mine: 1 as const }];
  const market = (extra: NonNullable<ComputerData['market']> = {}): ComputerData => deskLan('market', { market: { servers: ['MILL', 'DOCK'], server: 'MILL', ads, moderator: 0, max_ads: 40, max_title: 40, max_body: 600, ...extra } });
  it('lists the market, lets only the seller or the market machine remove a listing, and switches market', () => {
    const props = ui(market()); const { container } = render(<Computer {...props} />);
    expect(container.textContent).toContain('Market on MILL - 2 of 40 listings');
    expect(screen.getAllByRole('button', { name: 'Remove' })).toHaveLength(1);
    press('Remove');
    expect(props.act).not.toHaveBeenCalled();
    expect(screen.getByRole('group', { name: 'Remove Rope?' })).toBeTruthy();
    press('Confirm remove');
    expect(props.act).toHaveBeenCalledWith('market_delete', { value: 5 });
    press('DOCK');
    expect(props.act).toHaveBeenLastCalledWith('market_join', { value: 'DOCK' });
    cleanup();
    render(<Computer {...ui(market({ moderator: 1 }))} />);
    expect(screen.getAllByRole('button', { name: 'Remove' })).toHaveLength(2);
    cleanup();
    const none = render(<Computer {...ui(market({ servers: [], server: '', ads: [] }))} />);
    expect(none.container.textContent).toContain('No market on the network.');
    cleanup();
    render(<Computer {...ui(market({ max_ads: 2 }))} />);
    expect((screen.getByRole('button', { name: 'New listing' }) as HTMLButtonElement).disabled).toBe(true);
  });
  it('keeps a listing draft in the window and clears it only when the server says it is listed', () => {
    const props = ui(market()); const view = render(<Computer {...props} />);
    press('New listing');
    press('List it');
    expect(props.act).not.toHaveBeenCalled();
    expect(screen.getByRole('status').textContent).toBe('A listing needs an item and a price.');
    fireEvent.change(screen.getByLabelText('Item'), { target: { value: ' Salt cod ' } });
    fireEvent.change(screen.getByLabelText('Price'), { target: { value: '9 silver' } });
    fireEvent.change(screen.getByLabelText('Listing text'), { target: { value: 'x'.repeat(PAYLOAD_LIMIT + 1) } });
    press('List it');
    expect(props.act).not.toHaveBeenCalled();
    expect(screen.getByRole('status').textContent).toContain('too long to send');
    fireEvent.change(screen.getByLabelText('Listing text'), { target: { value: 'One barrel.' } });
    press('List it');
    expect(props.act).toHaveBeenCalledWith('market_post', { draft_id: expect.any(String), value: 1, title: 'Salt cod', price: '9 silver', body: 'One barrel.' });
    view.rerender(<Computer {...props} data={{ ...market(), ...draftReply(props, 'The market is full.') }} />);
    expect((screen.getByLabelText('Item') as HTMLInputElement).value).toBe(' Salt cod ');
    press('List it');
    view.rerender(<Computer {...props} data={{ ...market(), ...draftReply(props, 'Listed.') }} />);
    expect(screen.queryByLabelText('Item')).toBeNull();
    expect(screen.getByRole('table', { name: 'Listings' })).toBeTruthy();
  });
  const entries = [{ index: 7, book: 'PERMITS', id: 'P-014', holder: 'Mira Vale', notes: 'Fishing.' }];
  const reg = (extra: NonNullable<ComputerData['registry']> = {}, cli = false): ComputerData => (cli ? cliLan : deskLan)('registry', { registry: {
    servers: ['TOWNHALL'], server: 'TOWNHALL', books: ['DEEDS', 'PERMITS'], book: 'PERMITS', query: '', entries, clerk: 0, max_field: 40, max_notes: 600, ...extra } });
  it('reads a registry on the command line: opens a book, searches, and offers no writing away from the registry', () => {
    const props = ui(reg({}, true)); const { container } = render(<Computer {...props} />);
    expect(container.textContent).toContain("REGISTRY ON TOWNHALL. Entries are written only at the registry's own console.");
    expect(screen.queryByLabelText('Type a command')).toBeNull();
    expect(screen.queryByRole('button', { name: 'NEW ENTRY' })).toBeNull();
    expect(screen.queryByRole('button', { name: 'STRIKE' })).toBeNull();
    expect(screen.getByRole('button', { name: /PERMITS$/ }).textContent).toBe('> PERMITS');
    press('DEEDS');
    expect(props.act).toHaveBeenLastCalledWith('registry_book', { value: 1, book: 'DEEDS' });
    const box = screen.getByLabelText('Search by number, name or holder');
    expect((screen.getByRole('button', { name: 'SEARCH' }) as HTMLButtonElement).disabled).toBe(true);
    fireEvent.change(box, { target: { value: ' vale ' } });
    fireEvent.keyDown(box, { key: 'Enter' });
    expect(props.act).toHaveBeenLastCalledWith('registry_search', { value: 1, query: 'vale' });
    cleanup();
    const found = ui(reg({ book: '', query: 'vale' }, true)); const second = render(<Computer {...found} />);
    expect(second.container.textContent).toContain('SEARCH: vale - 1 found in every book');
    expect(screen.getByRole('columnheader', { name: 'BOOK' })).toBeTruthy();
    press('CLEAR SEARCH');
    expect(found.act).toHaveBeenLastCalledWith('registry_search', { value: 1, query: '' });
    cleanup();
    const none = render(<Computer {...ui(reg({ servers: [], server: '', books: [], entries: [] }, true))} />);
    expect(none.container.textContent).toContain('NO REGISTRY ON THE NETWORK.');
    expect(none.container.textContent).toContain('run NETWORK on a machine with a storage drive and start the registry.');
  });
  it('lets the registry machine write, amend and strike entries, keeping the draft until the server saves it', () => {
    const props = ui(reg({ clerk: 1 })); const view = render(<Computer {...props} />);
    press('Strike');
    expect(props.act).not.toHaveBeenCalled();
    press('Confirm strike');
    expect(props.act).toHaveBeenCalledWith('registry_delete', { value: 7 });
    press('AMEND P-014');
    expect((screen.getByLabelText('Book') as HTMLInputElement).value).toBe('PERMITS');
    fireEvent.change(screen.getByLabelText('Holder'), { target: { value: 'Mira Vale-Dunn' } });
    press('Save entry');
    expect(props.act).toHaveBeenLastCalledWith('registry_save', { draft_id: expect.any(String), value: 7, book: 'PERMITS', id: 'P-014', holder: 'Mira Vale-Dunn', notes: 'Fishing.' });
    view.rerender(<Computer {...props} data={{ ...reg({ clerk: 1 }), ...draftReply(props, 'That entry is gone.') }} />);
    expect((screen.getByLabelText('Holder') as HTMLInputElement).value).toBe('Mira Vale-Dunn');
    press('Save entry');
    view.rerender(<Computer {...props} data={{ ...reg({ clerk: 1 }), ...draftReply(props, 'Entry saved in PERMITS.') }} />);
    expect(screen.queryByLabelText('Holder')).toBeNull();
    press('New entry');
    expect((screen.getByLabelText('Book') as HTMLInputElement).value).toBe('PERMITS');
    press('Save entry');
    expect(screen.getByRole('status').textContent).toBe('An entry needs a book and a number or name.');
    fireEvent.change(screen.getByLabelText('Book'), { target: { value: 'plates' } });
    fireEvent.change(screen.getByLabelText('Number or name'), { target: { value: 'QY-77' } });
    press('Save entry');
    expect(props.act).toHaveBeenLastCalledWith('registry_save', { draft_id: expect.any(String), value: 0, book: 'PLATES', id: 'QY-77', holder: '', notes: '' });
  });
});

const hubs: NonNullable<ComputerData['smarthome']> = {
  hubs: [{ id: 'hub-1', name: 'hearth', owner: 'Mira Vale', access: 'resident' }, { id: 'hub-2', name: 'boathouse', owner: '', access: 'guest' }], hub: 'hub-1', access: 'resident', max_command: 200,
  devices: [{ label: 'porch lamp', kind: 'light', state: 'off' }, { label: 'kettle', kind: 'plug', state: 'on, no power' }, { label: 'front door', kind: 'lock', state: 'locked' }],
  help: 'Say "hearth" then: status, devices, time.',
};
const home = (shell: string, extra: NonNullable<ComputerData['smarthome']> = {}, more: ComputerData = {}): ComputerData =>
  ({ ...base, shell, active: 'smarthome', lan: { hostname: 'PHONE5550142', address: 7, fault: '' }, smarthome: { ...hubs, ...extra }, ...more });
describe('Computer, Smart Home program', () => {
  it('lists the hubs and the chosen hub\'s devices, and switches hub by its id', () => {
    const props = ui(home('desktop')); const { container } = render(<Computer {...props} />);
    expect(container.textContent).toContain('Hub: hearth - owned by Mira Vale. You are a resident.');
    const devices = screen.getByRole('table', { name: 'Devices on hearth' });
    expect(within(devices).getAllByRole('row')).toHaveLength(4);
    expect(devices.textContent).toContain('On, no power');
    expect(screen.getByRole('button', { name: /hearth$/ }).getAttribute('aria-current')).toBe('true');
    fireEvent.click(within(screen.getByRole('group', { name: 'Smart hubs' })).getByRole('button', { name: 'boathouse' }));
    expect(props.act).toHaveBeenLastCalledWith('home_hub', { value: 'hub-2' });
    expect(container.textContent).toContain('Say "hearth" then: status, devices, time.');
  });
  it('sends quick commands and a toggle for each device, worded by what the press will do', () => {
    const props = ui(home('cli')); render(<Computer {...props} />);
    // The command box is the one place to type.
    expect(screen.queryByLabelText('Type a command')).toBeNull();
    press('LIGHTS OFF');
    expect(props.act).toHaveBeenLastCalledWith('home_command', { value: 1, text: 'lights off' });
    press('LOCK UP');
    expect(props.act).toHaveBeenLastCalledWith('home_command', { value: 1, text: 'lock up' });
    press('SWITCH ON porch lamp');
    expect(props.act).toHaveBeenLastCalledWith('home_command', { value: 1, text: 'toggle porch lamp' });
    press('SWITCH OFF kettle');
    expect(props.act).toHaveBeenLastCalledWith('home_command', { value: 1, text: 'toggle kettle' });
    press('UNLOCK front door');
    expect(props.act).toHaveBeenLastCalledWith('home_command', { value: 1, text: 'toggle front door' });
  });
  it('sends a typed command once on Enter or Send, and shows the hub\'s reply from the status line', () => {
    const props = ui(home('desktop', {}, { status: 'Hearth: 2 devices off.' })); render(<Computer {...props} />);
    expect(screen.getByRole('status').textContent).toBe('Hearth: 2 devices off.');
    const box = screen.getByLabelText('Command for hearth') as HTMLInputElement;
    expect(box.maxLength).toBe(200);
    expect((screen.getByRole('button', { name: 'Send' }) as HTMLButtonElement).disabled).toBe(true);
    fireEvent.keyDown(box, { key: 'Enter' });
    expect(props.act).not.toHaveBeenCalled();
    fireEvent.change(box, { target: { value: '  timer 5 minutes ' } });
    fireEvent.keyDown(box, { key: 'Enter' });
    expect(props.act).toHaveBeenCalledWith('home_command', { value: 1, text: 'timer 5 minutes' });
    expect(box.value).toBe('');
    fireEvent.change(box, { target: { value: 'status' } });
    press('Send');
    expect(props.act).toHaveBeenCalledTimes(2);
  });
  it('gives a guest the status command only, with no devices, and says so', () => {
    const props = ui(home('desktop', { access: 'guest', devices: [] })); const { container } = render(<Computer {...props} />);
    expect(container.textContent).toContain('You are a guest.');
    expect(container.textContent).toContain('Only residents and the owner see and switch the devices.');
    expect(screen.queryByRole('table')).toBeNull();
    expect(screen.queryByRole('button', { name: 'Lights on' })).toBeNull();
    press('Status');
    expect(props.act).toHaveBeenLastCalledWith('home_command', { value: 1, text: 'status' });
  });
  it('says when no hub answers, when the hub has no devices, and shows a network fault instead', () => {
    const none = render(<Computer {...ui(home('cli', { hubs: [], hub: '', devices: [], help: '' }))} />);
    expect(none.container.textContent).toContain('NO SMART HUB ON THE NETWORK.');
    expect(screen.queryByLabelText(/^Command for/)).toBeNull();
    cleanup();
    const empty = render(<Computer {...ui(home('cli', { devices: [], access: 'owner' }))} />);
    expect(empty.container.textContent).toContain('NO DEVICES PAIRED WITH THIS HUB.');
    expect(empty.container.textContent).toContain('You are its owner.');
    cleanup();
    const off = render(<Computer {...ui({ ...base, active: 'smarthome', lan: { hostname: 'PHONE5550142', address: 0, fault: 'No wireless access point is in range.' } })} />);
    expect(off.container.textContent).toContain('OFF THE NETWORK. No wireless access point is in range.');
  });
  it('disables every command when the window is read-only', () => {
    render(<Computer {...ui(home('desktop'), false)} />);
    for (const name of ['Status', 'Lights on', 'SWITCH ON porch lamp', 'boathouse', 'Send']) expect((screen.getByRole('button', { name }) as HTMLButtonElement).disabled, name).toBe(true);
    expect((screen.getByLabelText('Command for hearth') as HTMLInputElement).disabled).toBe(true);
  });
});

const phone: ComputerData = { ...base, shell: 'mobile', os_name: 'Unga Mobile', os_version: '2026 edition' };
describe('Computer, phone shell', () => {
  it('shows a home screen of app icons, opens one and says why another cannot run without calling the server', () => {
    const props = ui(phone); const { container } = render(<Computer {...props} />);
    expect(container.querySelector('.computer-mobile')).toBeTruthy();
    expect(screen.queryByLabelText('Type a command')).toBeNull();
    expect(container.querySelector('.computer-phone-bar')!.textContent).toBe('Unga Mobile');
    const apps = within(screen.getByRole('region', { name: 'Apps' }));
    expect(apps.getAllByRole('button')).toHaveLength(2);
    expect(screen.getByRole('button', { name: /Home$/ }).getAttribute('aria-current')).toBe('true');
    fireEvent.click(apps.getByRole('button', { name: /^Ledger/ }));
    expect(props.act).not.toHaveBeenCalled();
    expect(screen.getByRole('status').textContent).toBe('Ledger is not available: Needs a tier 2 processor.');
    fireEvent.click(apps.getByRole('button', { name: 'Files' }));
    expect(props.act).toHaveBeenLastCalledWith('open_program', { value: 'files' });
    press('Power off');
    expect(props.act).toHaveBeenLastCalledWith('power', { value: 1 });
  });
  it('opens an app full screen with a Back button that sends home, and leaves out the program\'s own Home command', () => {
    const props = ui({ ...files({}), shell: 'mobile' }); const { container } = render(<Computer {...props} />);
    expect(screen.getByRole('region', { name: 'Files app' })).toBeTruthy();
    expect(screen.queryByRole('region', { name: 'Apps' })).toBeNull();
    expect(container.textContent).toContain('Printer ready - 12 sheets of paper');
    press('Copy to disk');
    expect(props.act).toHaveBeenLastCalledWith('copy_to_disk', { value: 1 });
    press('Back from Files');
    expect(props.act).toHaveBeenLastCalledWith('home', { value: 1 });
    press('Home');
    expect(props.act).toHaveBeenCalledTimes(3);
  });
  it('names each folded table cell by its column so a card reads without the column heads', () => {
    render(<Computer {...ui({ ...files({}), shell: 'mobile' })} />);
    const row = within(screen.getByRole('table', { name: 'Files on the drive' })).getAllByRole('row')[1];
    expect(Array.from(row.querySelectorAll('td')).map(cell => cell.getAttribute('data-label'))).toEqual(['Size', 'Commands']);
  });
  it('shows the signal in words while a network app is open, and the fault when there is none', () => {
    const { container } = render(<Computer {...ui({ ...phone, ...home('mobile') })} />);
    expect(container.querySelector('.computer-signal')!.textContent).toBe('Connected');
    expect(screen.getByRole('region', { name: 'Smart home app' })).toBeTruthy();
    cleanup();
    const off = render(<Computer {...ui({ ...phone, active: 'mail', lan: { hostname: 'PHONE5550142', address: 0, fault: 'No signal: no cell tower or access point is in range.' } })} />);
    expect(off.container.querySelector('.computer-signal')!.textContent).toBe('No signal');
    expect(screen.getByRole('region', { name: 'Mail app' }).textContent).toContain('Off the network. No signal: no cell tower or access point is in range.');
    cleanup();
    render(<Computer {...ui(phone)} />);
    expect(document.querySelector('.computer-signal')).toBeNull();
  });
  it('shows the phone\'s charge in the status bar, says when it is low, and shows none when it is not sent', () => {
    const { container } = render(<Computer {...ui({ ...phone, battery: 82, lan: { hostname: 'PHONE5550142', address: 7, fault: '' } })} />);
    expect(container.querySelector('.computer-phone-bar')!.textContent).toBe('Unga MobileConnected82%');
    expect(screen.getByLabelText('Battery 82%')).toBeTruthy();
    cleanup();
    render(<Computer {...ui({ ...phone, battery: 15 })} />);
    expect(screen.getByLabelText('Battery 15% - low').textContent).toBe('15% low');
    cleanup();
    render(<Computer {...ui({ ...phone, battery: 0 })} />);
    expect(screen.getByLabelText('Battery 0% - low')).toBeTruthy();
    cleanup();
    render(<Computer {...ui(phone)} />);
    expect(document.querySelector('.computer-battery')).toBeNull();
  });
  it('keeps a draft behind the Parts view, and offers nothing to press without power', () => {
    const props = ui({ ...files({ open: { index: 1, name: 'NOTES', body: 'old' } }), shell: 'mobile' });
    render(<Computer {...props} />);
    fireEvent.change(screen.getByLabelText('File text'), { target: { value: 'new text' } });
    press('Parts');
    expect(screen.getByRole('region', { name: 'Parts app' })).toBeTruthy();
    expect(screen.getByRole('table', { name: 'Installed parts' })).toBeTruthy();
    press('Back from Parts');
    expect(props.act).not.toHaveBeenCalled();
    expect((screen.getByLabelText('File text') as HTMLTextAreaElement).value).toBe('new text');
    cleanup();
    const off = render(<Computer {...ui({ ...phone, powered: 0 })} />);
    expect(screen.getByRole('status').textContent).toBe('No power.');
    expect(off.container.querySelectorAll('button,input,textarea')).toHaveLength(0);
  });
  it('disables the apps, Back and Power off when read-only, but not a look at the parts', () => {
    render(<Computer {...ui(phone, false)} />);
    expect((screen.getByRole('button', { name: 'Files' }) as HTMLButtonElement).disabled).toBe(true);
    expect((screen.getByRole('button', { name: 'Power off' }) as HTMLButtonElement).disabled).toBe(true);
    expect((screen.getByRole('button', { name: 'Parts' }) as HTMLButtonElement).disabled).toBe(false);
    cleanup();
    render(<Computer {...ui({ ...files({}), shell: 'mobile' }, false)} />);
    expect((screen.getByRole('button', { name: 'Back from Files' }) as HTMLButtonElement).disabled).toBe(true);
  });
});

describe('Computer, crew programs', () => {
  const crewed: ComputerData = { ...base, programs: [...base.programs!, { id: 'manifest', name: 'Crew Manifest', desc: 'Every department, its head and its crew with their posts.', available: 1, reason: '' },
    { id: 'messenger', name: 'Messenger', desc: 'Send short messages to anyone in the crew.', available: 1, reason: '' }] };
  const manifest = (shell = 'cli'): ComputerData => ({ ...crewed, shell, active: 'manifest', manifest: [
    { id: 'command', name: 'Command', colour: '#2b6cb0', head_title: 'Captain', head: 'Mira Vale', crew: [{ name: 'Mira Vale', post: 'Captain', head: 1, present: 1 }, { name: 'Tomas Reed', post: 'Pilot', head: 0, present: 1 }] },
    { id: 'engineering', name: 'Engineering', colour: 'red; background: url(x)', head_title: 'Chief Engineer', head: null, crew: [{ name: 'Odile Marsh', post: 'Waiting for a post', head: 0, present: 0 }] }] });
  const messenger = (extra: NonNullable<ComputerData['messenger']> = {}, shell = 'cli'): ComputerData => ({ ...crewed, shell, active: 'messenger', messenger: {
    me: 'Tomas Reed', max_chars: 300, contacts: [{ name: 'Mira Vale', post: 'Captain' }, { name: 'Ansel Brook', post: 'Reactor technician' }],
    messages: [{ from: 'Ansel Brook', to: 'Tomas Reed', text: 'Reactor two is back on.', time: '01:12', mine: 0 }, { from: 'Tomas Reed', to: 'Mira Vale', text: 'On my way.', time: '00:48', mine: 1 }], ...extra } });
  it('lists each department in order with its colour, its head first and absent members muted and marked', () => {
    const props = ui(manifest()); const { container } = render(<Computer {...props} />);
    const departments = within(screen.getByRole('region', { name: 'Crew Manifest' })).getAllByRole('region');
    expect(departments.map(row => row.getAttribute('aria-label'))).toEqual(['Command', 'Engineering']);
    expect(departments[0].textContent).toBe('Command- 2 membersMira ValeCaptainTomas ReedPilot');
    expect((departments[0] as HTMLElement).style.borderLeftColor).toBe('rgb(43, 108, 176)');
    expect((departments[0].querySelector('.computer-chip') as HTMLElement).style.background).toBe('rgb(43, 108, 176)');
    expect(departments[0].querySelector('.computer-crew-head')!.textContent).toBe('Mira ValeCaptain');
    // A colour that is not a plain hex colour is not drawn.
    expect(departments[1].getAttribute('style')).toBeNull();
    expect(departments[1].querySelector('.computer-crew-head')!.textContent).toBe('NO HEADChief Engineer');
    expect(departments[1].querySelector('.computer-crew-head .computer-dim')!.textContent).toBe('NO HEAD');
    const absent = departments[1].querySelectorAll('li')[1];
    expect(absent.className).toBe('computer-dim');
    expect(absent.textContent).toBe('Odile Marsh (absent)Waiting for a post');
    expect(container.textContent).toContain('CREW MANIFEST');
    press('HOME');
    expect(props.act).toHaveBeenCalledWith('home', { value: 1 });
  });
  it('shows the manifest and the messenger under their names on the desktop and the phone, with no network', () => {
    render(<Computer {...ui(manifest('desktop'))} />);
    expect(within(screen.getByRole('region', { name: 'Crew Manifest window' })).getByRole('region', { name: 'Engineering' }).textContent).toContain('No headChief Engineer');
    cleanup();
    render(<Computer {...ui(manifest('mobile'))} />);
    expect(within(screen.getByRole('region', { name: 'Crew Manifest app' })).getAllByRole('region')).toHaveLength(3);
    cleanup();
    render(<Computer {...ui(messenger({}, 'mobile'))} />);
    expect(screen.getByRole('region', { name: 'Messenger app' }).textContent).toContain('From Ansel Brook - 01:12Reactor two is back on.');
    cleanup();
    render(<Computer {...ui({ ...crewed, shell: 'desktop' })} />);
    expect(document.querySelector('.computer-glyph--manifest')).toBeTruthy();
    expect(document.querySelector('.computer-glyph--messenger')).toBeTruthy();
  });
  it('shows the messages newest first, mine apart from theirs, with the other name and the time', () => {
    render(<Computer {...ui(messenger())} />);
    const rows = within(screen.getByRole('list', { name: 'Messages' })).getAllByRole('listitem');
    expect(rows.map(row => row.textContent)).toEqual(['FROM Ansel Brook - 01:12Reactor two is back on.', 'TO Mira Vale - 00:48On my way.']);
    expect(rows.map(row => row.className)).toEqual(['computer-msg', 'computer-msg computer-msg--mine']);
    // The form answers whoever wrote last until another name is picked.
    const to = screen.getByLabelText('TO') as HTMLSelectElement;
    expect(to.value).toBe('Ansel Brook');
    expect(Array.from(to.options).map(option => option.textContent)).toEqual(['Mira Vale - Captain', 'Ansel Brook - Reactor technician']);
    // The typed command line steps aside for the message box.
    expect(screen.queryByLabelText('Type a command')).toBeNull();
    cleanup();
    const { container } = render(<Computer {...ui(messenger({ messages: [], contacts: [] }))} />);
    expect(container.textContent).toContain('NOBODY ELSE IS IN THE CREW YET.');
    expect(container.textContent).toContain('NO MESSAGES YET.');
    // With nobody to pick, the message box and SEND still stand.
    expect(screen.queryByLabelText('TO')).toBeNull();
    expect(screen.getByLabelText('Message text')).toBeTruthy();
  });
  it('says only crew members can send messages when the user is not crew, with nothing to write in', () => {
    for (const shell of ['cli', 'desktop', 'mobile']) {
      const { container } = render(<Computer {...ui(messenger({ me: null, contacts: [], messages: [] }, shell))} />);
      expect(screen.getByRole('region', { name: 'Messenger' }).querySelectorAll('p:not(.computer-prompt)')[shell === 'cli' ? 1 : 0].textContent).toBe('Only crew members can send messages.');
      expect(container.querySelectorAll('select,textarea')).toHaveLength(0);
      expect(screen.queryByRole('button', { name: /send/i })).toBeNull();
      cleanup();
    }
  });
  it('counts the characters, sends the message to the chosen name once, and clears it only when the server says it went', () => {
    const data = messenger();
    const props = ui(data); const view = render(<Computer {...props} />);
    const text = () => screen.getByLabelText('Message text') as HTMLTextAreaElement;
    expect(text().maxLength).toBe(300);
    press('SEND');
    expect(props.act).not.toHaveBeenCalled();
    expect(screen.getByRole('status').textContent).toBe('* Write a message first.');
    fireEvent.change(screen.getByLabelText('TO'), { target: { value: 'Mira Vale' } });
    fireEvent.change(text(), { target: { value: 'Docking in ten.' } });
    expect(view.container.textContent).toContain('15 of 300 characters');
    press('SEND');
    expect(props.act).toHaveBeenCalledTimes(1);
    expect(props.act).toHaveBeenCalledWith('messenger_send', { value: 1, to: 'Mira Vale', body: 'Docking in ten.', draft_id: expect.any(String) });
    // A refusal keeps the message; the server's words are the status line.
    view.rerender(<Computer {...props} data={{ ...data, ...draftReply(props, 'Nobody in the crew by that name.') }} />);
    expect(text().value).toBe('Docking in ten.');
    expect(screen.getByRole('status').textContent).toBe('* Nobody in the crew by that name.');
    press('SEND');
    view.rerender(<Computer {...props} data={{ ...data, ...draftReply(props, 'Message sent to Mira Vale.') }} />);
    expect(text().value).toBe('');
    expect(screen.getByRole('status').textContent).toBe('* Message sent to Mira Vale.');
    expect((screen.getByLabelText('TO') as HTMLSelectElement).value).toBe('Mira Vale');
  });
  it('disables the message form when the window is read-only', () => {
    render(<Computer {...ui(messenger(), false)} />);
    expect((screen.getByLabelText('Message text') as HTMLTextAreaElement).disabled).toBe(true);
    expect((screen.getByLabelText('TO') as HTMLSelectElement).disabled).toBe(true);
    expect((screen.getByRole('button', { name: 'SEND' }) as HTMLButtonElement).disabled).toBe(true);
  });
});

describe('Computer, uplink', () => {
  const uplink = (shell = 'cli', extra: NonNullable<ComputerData['uplink']> = {}): ComputerData => ({ ...base, shell, programs: [...base.programs!, { id: 'uplink', name: 'Uplink', desc: 'Spend crystals on equipment.', available: 1, reason: '' }],
    active: 'uplink', uplink: { crystals: 5, items: [
      { id: 'knife', name: 'Folding knife', desc: 'A sharp blade that fits in a pocket.', category: 'Weapons', cost: 2, affordable: 1 },
      { id: 'picks', name: 'Lockpick set', desc: 'Opens locked doors and lockers.', category: 'Tools', cost: 3, affordable: 1 },
      { id: 'pistol', name: 'Compact pistol', desc: '', category: 'Weapons', cost: 6, affordable: 0 },
      { id: 'tape', name: 'Tape', desc: 'Sticks.', cost: 1, affordable: 1 }], ...extra } });
  it('shows the balance and the items under their categories, each with its description and cost', () => {
    const { container } = render(<Computer {...ui(uplink())} />);
    const page = screen.getByRole('region', { name: 'Uplink' });
    expect(page.querySelector('.computer-uplink-balance')!.textContent).toBe('5 CRYSTALS');
    // Categories keep the order they first arrive in; an item without one goes under Other.
    const tables = within(page).getAllByRole('table');
    expect(tables.map(table => table.getAttribute('aria-label'))).toEqual(['Weapons', 'Tools', 'Other']);
    expect(Array.from(tables[0].querySelectorAll('thead th')).map(cell => cell.textContent)).toEqual(['Weapons', 'COST', 'COMMANDS']);
    expect(Array.from(tables[0].querySelectorAll('tbody tr')).map(row => row.textContent)).toEqual(['Folding knifeA sharp blade that fits in a pocket.2BUY', 'Compact pistol6BUY']);
    expect(tables[1].querySelector('tbody')!.textContent).toBe('Lockpick setOpens locked doors and lockers.3BUY');
    expect(container.textContent).toContain('UPLINK');
    cleanup();
    render(<Computer {...ui(uplink('cli', { crystals: 1, items: [] }))} />);
    expect(screen.getByRole('region', { name: 'Uplink' }).textContent).toContain('1 CRYSTALNOTHING FOR SALE.');
    expect(screen.getByRole('button', { name: 'LOCK UPLINK' })).toBeTruthy();
  });
  it('buys an item by its id, and will not buy one that costs too much', () => {
    const props = ui(uplink()); render(<Computer {...props} />);
    const dear = screen.getByRole('button', { name: 'Buy Compact pistol' }) as HTMLButtonElement;
    expect(dear.disabled).toBe(true);
    expect(dear.closest('tr')!.className).toBe('computer-dim');
    fireEvent.click(dear);
    expect(props.act).not.toHaveBeenCalled();
    const cheap = screen.getByRole('button', { name: 'Buy Folding knife' }) as HTMLButtonElement;
    expect(cheap.disabled).toBe(false);
    expect(cheap.closest('tr')!.className).toBe('');
    fireEvent.click(cheap);
    expect(props.act).toHaveBeenCalledTimes(1);
    expect(props.act).toHaveBeenCalledWith('uplink_buy', { value: 'knife' });
  });
  it('shows the server reply as the status line', () => {
    render(<Computer {...ui({ ...uplink(), status: 'Bought Folding knife for 2 crystals.' })} />);
    expect(screen.getByRole('status').textContent).toBe('* Bought Folding knife for 2 crystals.');
  });
  it('locks the uplink, and goes home', () => {
    const props = ui(uplink()); render(<Computer {...props} />);
    press('LOCK UPLINK');
    expect(props.act).toHaveBeenCalledWith('uplink_lock', { value: 1 });
    press('HOME');
    expect(props.act).toHaveBeenCalledWith('home', { value: 1 });
  });
  it('shows the uplink under its name on the desktop and the phone, with its own icon', () => {
    render(<Computer {...ui(uplink('desktop'))} />);
    const frame = screen.getByRole('region', { name: 'Uplink window' });
    expect(frame.querySelector('.computer-uplink-balance')!.textContent).toBe('5 crystals');
    expect(Array.from(frame.querySelectorAll('table')[0].querySelectorAll('thead th')).map(cell => cell.textContent)).toEqual(['Weapons', 'Cost', 'Commands']);
    expect(within(frame).getByRole('button', { name: 'Lock uplink' })).toBeTruthy();
    cleanup();
    render(<Computer {...ui(uplink('mobile'))} />);
    expect(within(screen.getByRole('region', { name: 'Uplink app' })).getAllByRole('table')).toHaveLength(3);
    cleanup();
    render(<Computer {...ui({ ...uplink('desktop'), active: '', uplink: null })} />);
    expect(document.querySelector('.computer-glyph--uplink')).toBeTruthy();
  });
  it('disables buying and locking when the window is read-only', () => {
    render(<Computer {...ui(uplink(), false)} />);
    expect((screen.getByRole('button', { name: 'Buy Folding knife' }) as HTMLButtonElement).disabled).toBe(true);
    expect((screen.getByRole('button', { name: 'LOCK UPLINK' }) as HTMLButtonElement).disabled).toBe(true);
  });
});
