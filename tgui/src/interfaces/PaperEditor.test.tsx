import { afterEach, expect, it, vi } from 'vitest';
import { act, cleanup, fireEvent, render, screen } from '@testing-library/react';
// Form tests isolate controls from core layout and native visual support.
// The real Book page/parser still render; full CSS guards are browser-tested.
vi.mock('tgui-core/components', () => ({
  Section: ({ children }: any) => <section>{children}</section>,
  NoticeBox: ({ children }: any) => <aside>{children}</aside>,
}));
vi.mock('./BookReader', async () => {
  const actual = await vi.importActual<any>('./BookReader');
  return { ...actual, BookReader: ({ data }: any) => <actual.BookPage runs={actual.bookRuns(data)} /> };
});
import { PaperEditor, paperEditorModel, paperEditParams, paperBookData, legacyPieces, sectionPieces, stampLabel, formPieces, openFields } from './PaperEditor';
import { bookRuns } from './BookReader';
import type { Data, ScreenProps } from '../types';
const EN = 'civ13:english:v1', RU = 'civ13:russian:v1';
function data(): Data {
  return { lease: 'a'.repeat(32), document_id: null, revision: 0, free_space: 3072,
    languages: [{ id: EN, name: 'English' },{ id: RU, name: 'Russian' }], default_language_id: EN,
    view: { legacy_name: 'Public item', legacy_body_html: '', sections: [] },
    draft_ink: 'white', draft_tool: 'pen', draft_signature: 'Fixture Name', response_serial: 0, result: 'ready' };
}
function committed(original: Data, text = 'Saved', result = 'saved'): Data {
  return { ...original, lease: 'c'.repeat(32), document_id: 'b'.repeat(32), revision: 1, response_serial: 1, result,
    view: { ...original.view, revision: 1, legacy_policy: 'legacy_unclassified',
      sections: [{ id: 'section-1', kind: 'body', language_id: EN, text, ink: '#ffffff', tool: 'pen' }] } };
}
function props(value = data()): ScreenProps { return { data: value, template: 'paper_editor.tmpl', interactive: true, act: vi.fn() }; }
const sent = (ui: ScreenProps, index = 0) => JSON.parse(String(vi.mocked(ui.act).mock.calls[index][1]?.value));
afterEach(() => { cleanup(); vi.useRealTimers(); });
it('requires a complete finite model and rejects unsupported metadata', () => {
  expect(paperEditorModel(data()).languages.map(x => x.id)).toEqual([EN,RU]);
  for (const mutate of [
    (d: Data) => d.view.legacy_body_html = 7,
    (d: Data) => d.view.legacy_body_html = 'x'.repeat(65537),
    (d: Data) => d.draft_tool = 'brush',
    (d: Data) => d.view.sections = [{ id: 'x', kind:'body', language_id:EN, text:'x',ink:'white',tool:'quill' }],
    (d: Data) => d.extra = 'HIDDEN_ORIGINAL',
    (d: Data) => d.default_language_id = 'civ13:unknown:v1',
    (d: Data) => d.languages.push(d.languages[0]),
    (d: Data) => d.revision = 0.5,
    (d: Data) => d.draft_ink = 'transparent',
    (d: Data) => d.draft_signature_bytes = -1,
    (d: Data) => d.draft_signature = 7,
    (d: Data) => d.draft_signature = 'x'.repeat(257),
    (d: Data) => d.view.sections = [{ id: 'x', kind:'body', language_id:EN, text:'x',ink:'white',tool:'pen',original:'SECRET' }],
  ]) { const d = data(); mutate(d); expect(() => paperEditorModel(d)).toThrow(); }
});
it('preserves raw Unicode/entity text as inert text through the reused page parser', () => {
  const raw = '&lt;img src=x&gt; <script>literal</script> \u65e5\u672c\u8a9e \ud83d\udea2';
  const d = committed(data(), raw);
  const ui = props(d); const { container } = render(<PaperEditor {...ui} />);
  const page = container.querySelector('article')!;
  expect(page.textContent).toBe(raw); expect(page.querySelector('script,img')).toBeNull();
  expect(bookRuns(paperBookData([{text:raw,kind:'body',ink:'#ffffff'}]))[0].text).toBe(raw);
  expect(page.style.backgroundColor).toBe('rgb(255, 255, 255)');
  expect(page.querySelectorAll('span')[0].style.color).toBe('rgb(255, 255, 255)');
  expect(page.querySelectorAll('[title],[aria-label],[aria-describedby],[hidden],button,input,textarea').length).toBe(0);
});
it('sends one bounded append with current language/identity and blocks duplicate clicks', () => {
  const ui = props(); const { rerender } = render(<PaperEditor {...ui} />);
  fireEvent.change(screen.getByLabelText('Writing language'), { target: { value: RU } });
  fireEvent.change(screen.getByLabelText('Writing text'), { target: { value: 'New writing' } });
  fireEvent.click(screen.getByRole('button', { name: 'Write' }));
  expect(ui.act).toHaveBeenCalledTimes(1); expect(vi.mocked(ui.act).mock.calls[0][0]).toBe('paper_edit');
  expect(sent(ui)).toEqual({operation:'append',lease:'a'.repeat(32),document_id:null,revision:0,language_id:RU,kind:'body',value:'New writing'});
  fireEvent.click(screen.getByRole('button',{name:'Write'})); expect(ui.act).toHaveBeenCalledTimes(1);
  rerender(<PaperEditor {...ui} data={committed(ui.data,'New writing')} />);
  expect((screen.getByLabelText('Writing text') as HTMLTextAreaElement).value).toBe('');
  expect(screen.getByText('Writing saved.')).toBeTruthy();
});
it('keeps rejected draft text and updates removed language choices from the server', () => {
  const ui=props();const {rerender}=render(<PaperEditor {...ui} />);
  fireEvent.change(screen.getByLabelText('Writing language'),{target:{value:RU}});
  fireEvent.change(screen.getByLabelText('Writing text'),{target:{value:'Keep draft'}});
  fireEvent.click(screen.getByRole('button',{name:'Write'}));
  const next={...ui.data,languages:[ui.data.languages[0]],response_serial:1,result:'rejected'};
  rerender(<PaperEditor {...ui} data={next} />);
  expect((screen.getByLabelText('Writing text') as HTMLTextAreaElement).value).toBe('Keep draft');
  expect((screen.getByLabelText('Writing language') as HTMLSelectElement).value).toBe(EN);
  expect(screen.queryByRole('option',{name:'Russian'})).toBeNull();
});
it('never replays an unconfirmed append and uses read-only refresh to recover', () => {
  vi.useFakeTimers();const ui=props();const {rerender}=render(<PaperEditor {...ui} />);
  fireEvent.change(screen.getByLabelText('Writing text'),{target:{value:'Possibly saved'}});
  fireEvent.click(screen.getByRole('button',{name:'Write'}));
  act(()=>vi.advanceTimersByTime(10001));expect(ui.act).toHaveBeenCalledTimes(1);
  expect((screen.getByRole('button',{name:'Write'}) as HTMLButtonElement).disabled).toBe(true);
  expect(screen.getByText('Writing is not confirmed. Refresh to check before trying again.')).toBeTruthy();
  fireEvent.click(screen.getByRole('button',{name:'Refresh'}));
  expect(sent(ui,1)).toEqual({operation:'refresh',lease:'a'.repeat(32)});
  act(()=>vi.advanceTimersByTime(30000));expect(ui.act).toHaveBeenCalledTimes(2);
  rerender(<PaperEditor {...ui} data={committed(ui.data,'Possibly saved','refreshed')} />);
  expect((screen.getByLabelText('Writing text') as HTMLTextAreaElement).value).toBe('');
});
it('uses the pen signature byte length when checking the remaining space', () => {
  const ui = props({ ...data(), draft_signature: 'Zoë', free_space: 3 });
  const { rerender } = render(<PaperEditor {...ui} />);
  fireEvent.change(screen.getByLabelText('Writing section'), { target: { value: 'signature' } });
  const sign = screen.getByRole('button', { name: 'Sign' }) as HTMLButtonElement;
  expect(sign.disabled).toBe(true);
  expect(screen.getByText('1 byte over the remaining space.')).toBeTruthy();
  fireEvent.click(sign);
  expect(ui.act).not.toHaveBeenCalled();
  rerender(<PaperEditor {...ui} data={{ ...ui.data, draft_signature: 'x'.repeat(256),
    draft_signature_bytes: 300, free_space: 280 }} />);
  expect(sign.disabled).toBe(true);
  expect(screen.getByText('20 bytes over the remaining space.')).toBeTruthy();
  rerender(<PaperEditor {...ui} data={{ ...ui.data, free_space: 4 }} />);
  expect(screen.getByText('0 of 4 bytes remaining after this writing.')).toBeTruthy();
  fireEvent.click(sign);
  expect(sent(ui)).toMatchObject({ kind: 'signature', value: '' });
});

it('signs with no client-supplied signature text and keeps cancel finite', () => {
  const ui=props();render(<PaperEditor {...ui} />);
  fireEvent.change(screen.getByLabelText('Writing section'),{target:{value:'signature'}});
  expect(screen.queryByLabelText('Writing text')).toBeNull();
  const preview=screen.getByLabelText('Draft preview').querySelector('article')!;
  expect(preview.textContent).toBe('Fixture Name');expect(preview.querySelector('span')!.style.fontStyle).toBe('italic');
  fireEvent.click(screen.getByRole('button',{name:'Sign'}));
  expect(sent(ui).kind).toBe('signature');expect(sent(ui).value).toBe('');
  expect(paperEditParams(paperEditorModel(data()),'cancel')).toEqual({value:JSON.stringify({operation:'cancel',lease:'a'.repeat(32)})});
});
it('does not truncate escaped payloads to fit the transport limit', () => {
  const ui=props();render(<PaperEditor {...ui} />);
  fireEvent.change(screen.getByLabelText('Writing text'),{target:{value:'\\'.repeat(3072)}});
  fireEvent.click(screen.getByRole('button',{name:'Write'}));
  expect(ui.act).not.toHaveBeenCalled();expect(screen.getByText('This text cannot fit in one submission.')).toBeTruthy();
});
it('enforces read-only and remaining-capacity controls without disabling refresh', () => {
  const ui=props({...data(),free_space:0});render(<PaperEditor {...ui} />);
  fireEvent.change(screen.getByLabelText('Writing text'),{target:{value:'Too long'}});
  expect((screen.getByRole('button',{name:'Write'}) as HTMLButtonElement).disabled).toBe(true);
  expect((screen.getByRole('button',{name:'Refresh'}) as HTMLButtonElement).disabled).toBe(false);
  fireEvent.submit(screen.getByLabelText('Writing text').closest('form')!);expect(ui.act).not.toHaveBeenCalled();
});

it('retains an unsupported draft without writing or triggering document fallback', () => {
  const ui=props();render(<PaperEditor {...ui} />);
  fireEvent.change(screen.getByLabelText('Writing text'),{target:{value:'Bad \ud800 draft'}});
  expect((screen.getByLabelText('Writing text') as HTMLTextAreaElement).value).toBe('Bad \ud800 draft');
  expect(screen.getByText('Some characters cannot be previewed. Edit the text before writing.')).toBeTruthy();
  expect((screen.getByRole('button',{name:'Write'}) as HTMLButtonElement).disabled).toBe(true);
  expect(ui.act).not.toHaveBeenCalled();
});

it('keeps a separate body draft when a signature is saved', () => {
  const ui=props();const {rerender}=render(<PaperEditor {...ui} />);
  fireEvent.change(screen.getByLabelText('Writing text'),{target:{value:'Unsent body'}});
  fireEvent.change(screen.getByLabelText('Writing section'),{target:{value:'signature'}});
  fireEvent.click(screen.getByRole('button',{name:'Sign'}));
  rerender(<PaperEditor {...ui} data={committed(ui.data,'Actual signature')} />);
  fireEvent.change(screen.getByLabelText('Writing section'),{target:{value:'body'}});
  expect((screen.getByLabelText('Writing text') as HTMLTextAreaElement).value).toBe('Unsent body');
});

it('shows old pencode HTML as inert styled text and appends new writing after it', () => {
  const legacy = '<font face="Verdana" color=blue><b>Orders</b><BR>March <i>north</i><img src=x onerror=alert(1)><script>alert(1)</script>'
    + '<span class="paper_field"></span><table><tr><td>a</td><td>b</td></tr></table><ul><li>one</li></ul></font>'
    + '<font face="Comic Sans MS" color=#ff0000><b>crayon</b></font><font face="Times New Roman"><i>Signed Name</i></font>';
  const pieces = legacyPieces(legacy);
  expect(pieces.map(p => p.br ? '|' : p.text).join('')).toBe('Orders|March north[stamp]|a b |\u2022 one|crayonSigned Name');
  expect(pieces[0]).toEqual({ text: 'Orders', ink: '#0000ff', face: 'verdana', bold: true, italic: false });
  expect(pieces.find(p => p.text === 'crayon')).toEqual({ text: 'crayon', ink: '#ff0000', face: 'comic', bold: true, italic: false });
  expect(pieces.find(p => p.text === 'Signed Name')).toMatchObject({ face: 'times', italic: true });
  const d = committed(data(), 'New line'); d.view.legacy_body_html = legacy;
  const ui = props(d); const { container } = render(<PaperEditor {...ui} />);
  const page = container.querySelector('article')!;
  expect(page.textContent).toBe('OrdersMarch north[stamp]a b \u2022 onecrayonSigned NameNew line');
  expect(page.querySelector('script,img,table,font,li')).toBeNull();
  expect(screen.getByLabelText('Writing text')).toBeTruthy();
});
it('drops unknown colours and faces, and keeps hostile markup inert', () => {
  const pieces = legacyPieces('<font color="javascript:x" face="Wingdings">a</font><style>b{}</style><iframe>c</iframe>&lt;d&gt;');
  expect(pieces).toEqual([{ text: 'a<d>', ink: '#000000', face: 'times', bold: false, italic: false }]);
  expect(legacyPieces('')).toEqual([]);
  expect(() => legacyPieces('<br>'.repeat(2000))).toThrow();
});
it('renders crayon writing bold in Comic Sans and accepts a crayon draft', () => {
  const d = committed(data(), 'Waxy'); d.draft_tool = 'crayon'; d.view.sections[0].tool = 'crayon';
  const model = paperEditorModel(d);
  expect(model.draft_tool).toBe('crayon');
  const runs = bookRuns(paperBookData(model.runs));
  expect(runs).toEqual([{ text: 'Waxy', ink: '#ffffff', face: 'comic', bold: true, italic: false }]);
  const ui = props(d); render(<PaperEditor {...ui} />);
  fireEvent.change(screen.getByLabelText('Writing text'), { target: { value: 'More wax' } });
  fireEvent.click(screen.getByRole('button', { name: 'Write' }));
  expect(sent(ui).value).toBe('More wax');
});
it('keeps line breaks and applies only [b], [i] and [br] to new writing', () => {
  const pieces = sectionPieces({ text: 'a\n[b]b[/b][br][i]c[/i] [u]d[/u]', kind: 'body', ink: '#000000', tool: 'pen' });
  expect(pieces.map(p => p.br ? '|' : `${p.text}${p.bold ? '!' : ''}${p.italic ? '/' : ''}`).join(',')).toBe('|,a,|,b!,|,c/, [u]d[/u]');
  const signature = sectionPieces({ text: '[b]Name', kind: 'signature', ink: '#000000', tool: 'pen' });
  expect(signature[1]).toEqual({ text: '[b]Name', ink: '#000000', face: 'times', bold: false, italic: true });
});

it('wraps the selection with formatting tags, inserts stamps at the caret and counts remaining space', () => {
  const ui=props({...data(),free_space:40});render(<PaperEditor {...ui} />);
  const area=screen.getByLabelText('Writing text') as HTMLTextAreaElement;
  expect(screen.getByText('40 of 40 bytes remaining after this writing.')).toBeTruthy();
  expect(screen.queryByLabelText('Draft preview')).toBeNull();
  fireEvent.change(area,{target:{value:'make this bold'}});
  area.setSelectionRange(10,14);fireEvent.click(screen.getByRole('button',{name:'Bold'}));
  expect(area.value).toBe('make this [b]bold[/b]');expect([area.selectionStart,area.selectionEnd]).toEqual([13,17]);
  expect(screen.getByText('19 of 40 bytes remaining after this writing.')).toBeTruthy();
  const preview=screen.getByLabelText('Draft preview').querySelector('article')!;
  expect(preview.textContent).toBe('make this bold');expect(preview.querySelectorAll('span')[1].style.fontWeight).toBe('700');
  area.setSelectionRange(area.value.length,area.value.length);fireEvent.click(screen.getByRole('button',{name:'Insert the date'}));
  expect(area.value).toBe('make this [b]bold[/b][date]');expect(area.selectionStart).toBe(27);
  fireEvent.change(area,{target:{value:'x'.repeat(41)}});
  expect(screen.getByText('1 byte over the remaining space.')).toBeTruthy();
  expect((screen.getByRole('button',{name:'Write'}) as HTMLButtonElement).disabled).toBe(true);
  expect(ui.act).not.toHaveBeenCalled();
});
it('writes with Ctrl+Enter, closes through the cancel operation and reports a full paper', () => {
  const ui=props();render(<PaperEditor {...ui} />);
  fireEvent.change(screen.getByLabelText('Writing text'),{target:{value:'Quick note'}});
  fireEvent.keyDown(screen.getByLabelText('Writing text'),{key:'Enter'});expect(ui.act).not.toHaveBeenCalled();
  fireEvent.keyDown(screen.getByLabelText('Writing text'),{key:'Enter',ctrlKey:true});
  expect(sent(ui).value).toBe('Quick note');expect(screen.getByText('Sending to the paper...')).toBeTruthy();
  expect((screen.getByRole('button',{name:'Bold'}) as HTMLButtonElement).disabled).toBe(true);
  cleanup();const closing=props();render(<PaperEditor {...closing} />);
  fireEvent.click(screen.getByRole('button',{name:'Close'}));expect(sent(closing)).toEqual({operation:'cancel',lease:'a'.repeat(32)});
  cleanup();render(<PaperEditor {...props({...data(),free_space:0})} />);
  expect(screen.getByText('This paper is full.')).toBeTruthy();expect(screen.getByText('Nothing is written on this paper yet.')).toBeTruthy();
});
it('renders written titles bold and keeps body text regular', () => {
  const title=sectionPieces({ text: 'Heading [b]x[/b] y', kind: 'title', ink: '#000000', tool: 'pen' });
  expect(title.slice(1).map(p=>`${p.text}${p.bold?'!':''}`)).toEqual(['Heading !','x!',' y!']);
  const body=sectionPieces({ text: 'plain', kind: 'body', ink: '#000000', tool: 'pen' });
  expect(body[1]).toEqual({ text: 'plain', ink: '#000000', face: 'verdana', bold: false, italic: false });
});

it('names a legacy stamp impression from its alt text, as inert text', () => {
  expect(stampLabel('APPROVED ink stamp')).toBe('[stamp: APPROVED ink stamp]');
  expect(stampLabel(null)).toBe('[stamp]');
  expect(stampLabel('   ')).toBe('[stamp]');
  expect(stampLabel('x'.repeat(200))).toBe(`[stamp: ${'x'.repeat(64)}]`);
  const pieces = legacyPieces('Orders<img src="paperstamp_stamp-approved.png" alt="APPROVED ink stamp" onerror=alert(1)>');
  expect(pieces.map(p => p.text).join('')).toBe('Orders[stamp: APPROVED ink stamp]');
});

function formData(answered: boolean): Data {
  const base = committed(data());
  const sections: Data[] = [{ id: 'section-1', kind: 'field_label', language_id: EN, text: 'Name', ink: '#000000', tool: 'pen' },
    { id: 'section-2', kind: 'field_label', language_id: EN, text: 'Rank', ink: '#000000', tool: 'pen' }];
  if (answered) sections.push({ id: 'section-3', kind: 'field_answer', language_id: EN, text: 'Ada', ink: '#0000ff', tool: 'pen', target: 'section-1' });
  return { ...base, view: { ...base.view, sections } };
}
it('draws answers on their blank line and lists only open blanks', () => {
  const model = paperEditorModel(formData(true));
  expect(formPieces(model.runs).map(p => p.br ? '|' : p.text).join('')).toBe('|Name: Ada|Rank: __________');
  expect(openFields(model.runs)).toEqual([{ id: 'section-2', text: 'Rank' }]);
  expect(paperEditParams(model, 'append', EN, 'field_answer', 'Major', 'section-2')).toEqual({ value: JSON.stringify({ operation: 'append', lease: model.lease, document_id: model.document_id, revision: 1, language_id: EN, kind: 'field_answer', value: 'Major', target: 'section-2' }) });
  expect(JSON.parse(paperEditParams(model, 'append', EN, 'body', 'x', 'section-2').value as string)).not.toHaveProperty('target');
});
it('rejects answers with no target, unknown targets or targets on other kinds', () => {
  const bad = formData(true);
  const sections = bad.view.sections as Data[];
  for (const change of [(s: Data[]) => { delete s[2].target; }, (s: Data[]) => { s[2].target = 'nowhere'; }, (s: Data[]) => { s[0].target = 'section-1'; }]) {
    const copy = structuredClone(bad); change(copy.view.sections as Data[]);
    expect(() => paperEditorModel(copy)).toThrow();
  }
  expect(sections.length).toBe(3);
});
it('fills the chosen blank from the editor form', () => {
  const ui = props(formData(false));
  render(<PaperEditor {...ui} />);
  fireEvent.change(screen.getByLabelText('Writing section'), { target: { value: 'field_answer' } });
  fireEvent.change(screen.getByLabelText('Blank to fill'), { target: { value: 'section-2' } });
  fireEvent.change(screen.getByLabelText('Writing text'), { target: { value: 'Major' } });
  fireEvent.click(screen.getByText('Write'));
  expect(sent(ui)).toMatchObject({ kind: 'field_answer', target: 'section-2', value: 'Major' });
});

it('preserves authored answer breaks in both the draft and saved document', () => {
  const ui = props(formData(false));
  const { rerender } = render(<PaperEditor {...ui} />);
  const answer = '\nAda\nLovelace[br]Countess';
  fireEvent.change(screen.getByLabelText('Writing section'), { target: { value: 'field_answer' } });
  fireEvent.change(screen.getByLabelText('Writing text'), { target: { value: answer } });
  const lines = (name: string) => Array.from(screen.getByLabelText(name).querySelector('article')!.children,
    child => child.querySelector('br') ? '|' : child.textContent).join('');
  expect(lines('Draft preview')).toBe('Name: |Ada|Lovelace|Countess');
  fireEvent.click(screen.getByRole('button', { name: 'Write' }));
  expect(sent(ui)).toMatchObject({ value: answer, target: 'section-1' });
  const saved = formData(true);
  saved.view.sections[2].text = answer;
  rerender(<PaperEditor {...ui} data={{ ...saved, response_serial: 2 }} />);
  expect(lines('Document')).toBe('Name: |Ada|Lovelace|Countess|Rank: __________');
});

it.each([
  { kind: 'field_answer', space: 5, overflow: 'ééé', exact: 'a🚢', warning: 'This text exceeds the remaining space.' },
  { kind: 'field_label', space: 3072, overflow: 'é'.repeat(65), exact: 'é'.repeat(64), warning: "A blank's name can be at most 128 bytes." },
])('checks UTF-8 limits and only submits valid $kind drafts', ({ kind, space, overflow, exact, warning }) => {
  const ui = props({ ...formData(false), free_space: space });
  render(<PaperEditor {...ui} />);
  fireEvent.change(screen.getByLabelText('Writing section'), { target: { value: kind } });
  const area = screen.getByLabelText('Writing text');
  const button = screen.getByRole('button', { name: 'Write' }) as HTMLButtonElement;
  fireEvent.change(area, { target: { value: overflow } });
  expect(screen.getByText(warning)).toBeTruthy();
  expect(button.disabled).toBe(true);
  fireEvent.keyDown(area, { key: 'Enter', ctrlKey: true });
  fireEvent.submit(area.closest('form')!);
  expect(ui.act).not.toHaveBeenCalled();
  fireEvent.change(area, { target: { value: exact } });
  expect(screen.queryByText(warning)).toBeNull();
  expect(button.disabled).toBe(false);
  fireEvent.click(button);
  expect(sent(ui)).toMatchObject({ kind, value: exact });
});

it.each([0, 1])('uses the full visible caption and corresponding target of blank %i', index => {
  const form = formData(false);
  const prefix = 'Enter the names of officers eligible to sign this requisition - ';
  const captions = [prefix + 'town hall', prefix + 'harbor'];
  form.view.sections.forEach((section: Data, i: number) => { section.text = captions[i]; });
  const ui = props(form);
  render(<PaperEditor {...ui} />);
  fireEvent.change(screen.getByLabelText('Writing section'), { target: { value: 'field_answer' } });
  const options = captions.map(name => screen.getByRole('option', { name }) as HTMLOptionElement);
  expect(options.map(option => option.value)).toEqual(['section-1', 'section-2']);
  fireEvent.change(screen.getByLabelText('Blank to fill'), { target: { value: options[index].value } });
  fireEvent.change(screen.getByLabelText('Writing text'), { target: { value: 'Ada' } });
  fireEvent.click(screen.getByRole('button', { name: 'Write' }));
  expect(sent(ui)).toMatchObject({ kind: 'field_answer', target: 'section-' + (index + 1) });
});
