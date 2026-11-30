import React from 'react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { cleanup, fireEvent, screen } from '@testing-library/react';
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
    render(<Computer {...ui({ ...base, shell: 'desktop' })} />);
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
    expect(props.act).toHaveBeenCalledWith('mail_send', { value: 1, to: 'MILL@POST', subject: 'Cart', body: 'Noon at the dock.' });
    // Refused: the draft stays to be corrected.
    view.rerender(<Computer {...props} data={{ ...data, status: 'No mail server by that name.' }} />);
    expect((screen.getByLabelText('Mail text') as HTMLTextAreaElement).value).toBe('Noon at the dock.');
    expect(screen.getByRole('status').textContent).toBe('* No mail server by that name.');
    press('SEND');
    view.rerender(<Computer {...props} data={{ ...data, status: 'Mail sent to MILL@POST.' }} />);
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
    expect(props.act).toHaveBeenLastCalledWith('board_post', { value: 1, title: 'Lost key', body: 'Found on the quay.' });
    view.rerender(<Computer {...props} data={{ ...data, status: 'Posted.', board: board({ thread: 'Lost key', posts: [{ index: 9, author: 'HARBOUR-1', body: 'Found on the quay.' }] }) }} />);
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
    expect(props.act).toHaveBeenCalledWith('board_post', { value: 1, title: 'Harbour rota', body: 'Me too.' });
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
