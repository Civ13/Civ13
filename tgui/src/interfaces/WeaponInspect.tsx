import { useEffect, useState, type DragEvent, type ReactNode } from 'react';
import { Button } from 'tgui-core/components';
import type { WeaponInspectData, WeaponInspectFact, WeaponInspectPart, WeaponInspectSlot } from '../data';
import type { ScreenProps } from '../types';
import { list, str } from './common';
import { Pill, type Tone } from './kit';

// The Inspect Weapon window (design by Fable): the weapon drawn large with a
// labelled slot box beside each place a part goes, and under it the parts you
// carry. Drag a part onto its slot, or select it and press Fit here; drag a
// fitted part down to the tray, or press Remove. The server checks every ask.
// A weapon someone else holds, or one lying nearby, is shown to look at only.

// The picture is 32 game pixels a side, drawn seven times larger.
const GUN = 224, GUTTER = 22, BOX = 136, GAP = 10;
const TONES = new Set(['good', 'warn', 'info', 'ready', 'progress', 'muted']);
const PICTURE = /^(stor|winsp)_[0-9a-f]{32}\.png$/;

function Sprite({ image, size = 32, className = 'winsp-sprite' }: { image: unknown; size?: number; className?: string }) {
  const src = typeof image === 'string' && PICTURE.test(image) ? image : '';
  return src ? <img className={className} src={src} width={size} height={size} alt="" draggable={false} />
    : <span className={`${className} winsp-sprite-none`} style={{ width: size, height: size }} aria-hidden="true" />;
}

// "needs a screwdriver" becomes "needs a screwdriver." for the end of a line, and "Needs a screwdriver." for a line of its own.
function clause(text: unknown): string {
  const plain = str(text).trim();
  return plain && !/[.!?]$/.test(plain) ? `${plain}.` : plain;
}
export function sentence(text: unknown): string {
  const plain = clause(text);
  return plain.charAt(0).toUpperCase() + plain.slice(1);
}
// ready: the tool is at hand ("firearm bench ready"); otherwise the slot says what it needs.
function toolText(tool: unknown, ready = false): string {
  const plain = str(tool).trim();
  if (!plain || plain === 'by hand') return 'by hand';
  return ready ? `${plain} ready` : `needs a ${plain}`;
}
function fraction(value: unknown): number {
  const n = Number(value);
  return Number.isFinite(n) ? Math.min(1, Math.max(0, n)) : 0.5;
}

// Slot boxes stand left and right of the picture: the slots nearer the stock on the left, each side top to bottom.
export function arrange<T extends { x?: number; y?: number }>(slots: T[]): { left: T[]; right: T[] } {
  const byX = slots.map((slot, i) => ({ slot, i })).sort((a, b) => fraction(a.slot.x) - fraction(b.slot.x) || a.i - b.i);
  const cut = Math.floor(slots.length / 2);
  const byY = (rows: typeof byX) => rows.sort((a, b) => fraction(a.slot.y) - fraction(b.slot.y) || a.i - b.i).map(row => row.slot);
  return { left: byY(byX.slice(0, cut)), right: byY(byX.slice(cut)) };
}

function Facts({ title, rows }: { title: string; rows: WeaponInspectFact[] }) {
  if (!rows.length) return null;
  return <div className="winsp-facts" role="group" aria-label={title}>
    <h2>{title}</h2>
    <ul>{rows.map((row, i) => {
      const tone = TONES.has(str(row.tone)) ? str(row.tone) as Tone : null;
      return <li key={i}><span>{str(row.label)}</span> {tone ? <Pill tone={tone}>{str(row.value)}</Pill> : <b>{str(row.value)}</b>}</li>;
    })}</ul>
  </div>;
}

type View = 'attachments' | 'internals';
type Drag = { kind: 'fit'; ref: string } | { kind: 'remove'; slot: string };

export function WeaponInspect(ui: ScreenProps<WeaponInspectData>) {
  const { data, act, interactive } = ui;
  const sockets = list(data.sockets);
  const internals = data.internals && typeof data.internals === 'object' ? data.internals : null;
  const views: View[] = [];
  if (sockets.length || !internals) views.push('attachments');
  if (internals) views.push('internals');
  const [chosen, setView] = useState<View>(data.view === 'internals' ? 'internals' : 'attachments');
  const view = views.includes(chosen) ? chosen : views[0];
  const inner = view === 'internals';

  const slots: WeaponInspectSlot[] = inner ? list(internals?.slots) : sockets;
  const parts: WeaponInspectPart[] = inner ? list(internals?.carried) : list(data.carried);
  const targetOf = (part: WeaponInspectPart) => str(inner ? part.slot : part.socket);
  const busy = !!data.busy;
  const readonly = !!data.readonly;
  const can = interactive && !busy && !readonly;

  const [picked, setPicked] = useState('');
  const [hotPart, setHotPart] = useState('');
  const [hotSlot, setHotSlot] = useState('');
  const [drag, setDrag] = useState<Drag | null>(null);
  const [over, setOver] = useState('');
  const [presetName, setPresetName] = useState('');
  const presets = list((data as Record<string, unknown>).presets);
  const partOf = (ref: string) => parts.find(part => str(part.ref) === ref);
  const slotOf = (id: string) => slots.find(slot => str(slot.id) === id);
  // A selection lasts only while that part is still carried and still fits.
  useEffect(() => { setPicked(old => { const part = partOf(old); return part && !part.block ? old : ''; }); setDrag(null); setOver(''); }, [data, view]);

  const fit = (ref: string) => { if (!can || !ref) return; act(inner ? 'part_fit' : 'fit', { value: ref }); setPicked(''); };
  const remove = (id: string) => { if (!can || !id) return; act(inner ? 'part_remove' : 'remove', { value: id }); };
  const endDrag = () => { setDrag(null); setOver(''); };

  // The part the player is pointing at, in order: the one being dragged, the one under the pointer, the selected one.
  const activePart = partOf(drag?.kind === 'fit' ? drag.ref : hotPart || picked);
  const litSlot = drag?.kind === 'remove' ? '' : activePart ? targetOf(activePart) : '';
  const pickedPart = partOf(picked);

  // One line under the picture says what the pointed-at part would do.
  let hint: ReactNode = 'Drag a part onto its slot, or select it and press Fit here.';
  let hintTone = '';
  if (busy) { hint = 'Work is under way on this weapon. Wait for it to finish.'; hintTone = 'busy'; }
  else if (drag?.kind === 'remove') {
    const slot = slotOf(drag.slot);
    hint = over === 'tray' && slot?.part?.preview ? sentence(slot.part.preview) : 'Drop it on the parts you carry to remove it.';
    hintTone = 'go';
  } else if (activePart) {
    const slot = slotOf(targetOf(activePart));
    const where = slot ? str(slot.label).toLowerCase() : '';
    if (activePart.block) { hint = `Can't fit ${str(activePart.name)}: ${clause(activePart.block)}`; hintTone = 'no'; }
    else if (drag && over !== targetOf(activePart)) { hint = where ? `Drop it on the ${where} slot.` : 'Drop it on its slot.'; hintTone = 'go'; }
    else { hint = sentence(activePart.preview) || (where ? `Fits the ${where}.` : 'It fits.'); hintTone = 'go'; }
  } else if (hotSlot) {
    const slot = slotOf(hotSlot);
    const fits = parts.filter(part => targetOf(part) === hotSlot);
    if (slot?.part) hint = slot.part.block ? `Can't remove ${str(slot.part.name)}: ${clause(slot.part.block)}` : sentence(slot.part.preview) || 'Drag it down to the parts you carry to remove it.';
    else if (slot) hint = fits.length ? `${fits.length === 1 ? 'One part' : `${fits.length} parts`} you carry ${fits.length === 1 ? 'goes' : 'go'} in the ${str(slot.label).toLowerCase()} slot.` : `You carry nothing for the ${str(slot.label).toLowerCase()} slot.`;
  }

  const { left, right } = arrange(slots);
  const rows = Math.max(left.length, right.length, 1);
  const height = Math.max(GUN + 16, rows * BOX + (rows - 1) * GAP + 8);
  const gunTop = (height - GUN) / 2;
  const boxTop = (count: number, i: number) => (height - (count * BOX + (count - 1) * GAP)) / 2 + i * (BOX + GAP);
  const width = GUN + GUTTER * 2;

  const renderSlot = (slot: WeaponInspectSlot, side: 'left' | 'right', i: number, count: number) => {
    const id = str(slot.id);
    const part = slot.part && typeof slot.part === 'object' ? slot.part : null;
    const label = str(slot.label);
    const fitsHere = !!pickedPart && !pickedPart.block && targetOf(pickedPart) === id;
    const dragFits = drag?.kind === 'fit' && !!activePart && !activePart.block && targetOf(activePart) === id;
    const lit = litSlot === id || hotSlot === id;
    let cls = `winsp-slot winsp-slot-${side}`;
    if (part) cls += ' winsp-slot-full';
    if (lit) cls += activePart?.block && litSlot === id ? ' winsp-slot-no' : ' winsp-slot-lit';
    if (dragFits && over === id) cls += ' winsp-slot-drop';
    // Slots whose tool is at hand stand out from the ones that need a tool or bench the player lacks.
    const ready = !readonly && slot.ready !== undefined && slot.ready !== null ? !!slot.ready : null;
    if (ready !== null) cls += ready ? ' winsp-slot-ready' : ' winsp-slot-wait';
    // An empty slot names the carried parts that go in it.
    const waiting = part ? [] : parts.filter(other => targetOf(other) === id).map(other => str(other.name));
    const condition = part && part.condition !== undefined && part.condition !== null ? Math.round(Number(part.condition) || 0) : null;
    return <div key={id} className={cls} role="group" aria-label={`${label} slot`} style={{ top: boxTop(count, i), height: BOX }}
      onMouseEnter={() => setHotSlot(id)} onMouseLeave={() => setHotSlot(old => old === id ? '' : old)}
      onClick={fitsHere ? () => fit(picked) : undefined}
      onDragOver={readonly ? undefined : (event: DragEvent) => { if (drag?.kind !== 'fit') return; if (dragFits && can) event.preventDefault(); setOver(id); }}
      onDragLeave={readonly ? undefined : () => setOver(old => old === id ? '' : old)}
      onDrop={readonly ? undefined : (event: DragEvent) => { event.preventDefault(); if (dragFits && drag?.kind === 'fit') fit(drag.ref); endDrag(); }}>
      <div className="winsp-slot-head"><strong>{label}</strong><small>{toolText(slot.tool, !!ready)}</small></div>
      {part ? <div className={`winsp-fitted${can && !part.block ? ' winsp-grab' : ''}`} title={str(part.name)} draggable={can && !part.block}
        onDragStart={(event: DragEvent) => {
          if (!can || part.block) { event.preventDefault(); return; }
          event.dataTransfer?.setData('text/plain', str(part.name));
          if (event.dataTransfer) event.dataTransfer.effectAllowed = 'move';
          setDrag({ kind: 'remove', slot: id }); setHotSlot(''); setHotPart('');
        }}>
        {inner ? null : <Sprite image={part.image} />}
        <span className="winsp-fitted-text"><b>{str(part.name)}</b>{condition !== null && <small>{condition}% condition</small>}</span>
      </div> : <div className="winsp-vacant">
        {slot.required ? <Pill tone="warn">Missing</Pill> : <Pill tone="muted">Empty</Pill>}
        {!inner && id === 'optic' && !!data.iron_sights && <small>Iron sights in use</small>}
      </div>}
      {readonly ? null : part ? part.block ? <p className="winsp-why" title={sentence(part.block)}>Can&apos;t remove: {clause(part.block)}</p>
        : part.preview ? <p className="winsp-note">{sentence(part.preview)}</p> : null
        : waiting.length && !fitsHere ? <p className="winsp-note">You carry: {waiting.join(', ')}</p> : null}
      <div className="winsp-slot-foot">
        {readonly ? null : part ? <Button disabled={!can || !!part.block} onClick={() => remove(id)}>Remove</Button>
          : fitsHere ? <Button className="winsp-primary" disabled={!can} onClick={(event: any) => { event?.stopPropagation?.(); fit(picked); }}>Fit here</Button> : null}
      </div>
    </div>;
  };

  // A leader runs from each marker on the picture to the middle of its box.
  const leader = (slot: WeaponInspectSlot, side: 'left' | 'right', i: number, count: number) => {
    const id = str(slot.id);
    const mx = GUTTER + fraction(slot.x) * GUN, my = gunTop + fraction(slot.y) * GUN;
    const cy = boxTop(count, i) + BOX / 2;
    const edge = side === 'left' ? 0 : width, knee = side === 'left' ? 10 : width - 10;
    const lit = litSlot === id || hotSlot === id;
    const wait = !readonly && slot.ready !== undefined && slot.ready !== null && !slot.ready;
    return <g key={id} className={`winsp-leader${lit ? ' winsp-leader-lit' : ''}${slot.part ? ' winsp-leader-full' : ''}${wait ? ' winsp-leader-wait' : ''}`}>
      <polyline points={`${edge},${cy} ${knee},${cy} ${mx},${my}`} />
      <circle cx={mx} cy={my} r={lit ? 6 : 4.5} />
    </g>;
  };

  const trayDrop = drag?.kind === 'remove';
  const renderPart = (part: WeaponInspectPart) => {
    const ref = str(part.ref);
    const name = str(part.name);
    const blocked = !!part.block;
    const isPicked = picked === ref;
    const lit = !drag && !!hotSlot && targetOf(part) === hotSlot;
    const condition = part.condition !== undefined && part.condition !== null ? `${Math.round(Number(part.condition) || 0)}% condition. ` : '';
    const line = blocked ? `Can't fit: ${clause(part.block)}${inner && part.preview ? ` ${sentence(part.preview)}` : ''}` : sentence(part.preview) || 'It fits.';
    let cls = 'winsp-part';
    if (blocked) cls += ' winsp-part-off';
    if (isPicked) cls += ' winsp-part-picked';
    else if (lit) cls += ' winsp-part-lit';
    const pending = inner ? str(part.pending) : '';
    return <li key={ref} className={cls} onMouseEnter={() => setHotPart(ref)} onMouseLeave={() => setHotPart(old => old === ref ? '' : old)}>
      <button type="button" className="winsp-part-main" title={name} aria-pressed={isPicked} aria-disabled={blocked || !can}
        draggable={can && !blocked} onFocus={() => setHotPart(ref)} onBlur={() => setHotPart(old => old === ref ? '' : old)}
        onClick={() => { if (can && !blocked) setPicked(old => old === ref ? '' : ref); }}
        onDragStart={(event: DragEvent) => {
          event.dataTransfer?.setData('text/plain', name);
          if (event.dataTransfer) event.dataTransfer.effectAllowed = 'move';
          setDrag({ kind: 'fit', ref });
        }}>
        <Sprite image={part.image} />
        <span className="winsp-part-text"><strong>{name}</strong><small>{condition}{line}</small>
          {inner && part.salvage_block ? <small>{sentence(part.salvage_block)}</small> : null}</span>
      </button>
      <span className="winsp-part-actions">
        <Button className={blocked ? undefined : 'winsp-primary'} disabled={!can || blocked} onClick={() => fit(ref)}>Fit</Button>
        {inner && !pending && <Button disabled={!can || !!part.salvage_block} onClick={() => act('part_salvage', { value: ref })}>Salvage</Button>}
      </span>
      {pending ? <div className="winsp-confirm" role="group" aria-label={`Salvage ${name}`}>
        <span>{sentence(pending)}</span>
        <Button className="winsp-primary" disabled={!can} onClick={() => act('part_salvage_confirm', { value: ref })}>Salvage it</Button>
        <Button disabled={!interactive} onClick={() => act('part_salvage_cancel')}>Keep</Button>
      </div> : null}
    </li>;
  };

  const magazines = list(internals?.magazines).map(str).filter(Boolean);
  const trayTitle = inner ? 'Internal parts you carry' : 'Attachments you carry';
  const needs = readonly ? [] : list(data.needs);
  const where = str(data.where).trim();
  // bench is the name of the firearm bench next to the player, null when there is none, and absent from older data.
  const bench = str(data.bench).trim();
  return <div className={`winsp${busy ? ' winsp-busy' : ''}${readonly ? ' winsp-readonly' : ''}`} onDragEnd={endDrag}>
    {readonly ? <p className="winsp-where" role="note"><Pill tone="info">Look only</Pill> <span>{where || 'You can look but not change it.'}</span></p> : null}
    <div className={needs.length ? 'winsp-top' : 'winsp-top winsp-top-one'}>
      <Facts title="Status" rows={list(data.status)} />
      <Facts title="To work on it" rows={needs} />
    </div>
    <div className="winsp-bar">
      {views.length > 1 ? <div className="winsp-tabs" role="tablist" aria-label="Parts shown">
        {views.map(name => <button key={name} type="button" role="tab" aria-selected={view === name} className={view === name ? 'winsp-tab winsp-tab-on' : 'winsp-tab'}
          onClick={() => setView(name)}>{name === 'internals' ? 'Internals' : 'Attachments'}</button>)}
      </div> : <h2 className="winsp-title">{inner ? 'Internals' : 'Attachments'}</h2>}
      <span className="winsp-bar-end">
        {readonly || data.bench === undefined ? null : bench ? <Pill tone="good">At the {bench}</Pill> : <Pill tone="muted">No firearm bench here</Pill>}
        {readonly ? null : busy ? <Pill tone="progress">Work in progress</Pill> : <span className="winsp-bar-note">Hold the weapon unloaded to change it.</span>}
      </span>
    </div>
    {slots.length ? <div className="winsp-stage" role="group" aria-label={inner ? 'Internal parts' : 'Attachment slots'} style={{ height }}>
      <div className="winsp-side">{left.map((slot, i) => renderSlot(slot, 'left', i, left.length))}</div>
      <div className="winsp-gun" style={{ width, height }}>
        <Sprite image={data.image} size={GUN} className="winsp-picture" />
        <svg width={width} height={height} viewBox={`0 0 ${width} ${height}`} aria-hidden="true">
          {left.map((slot, i) => leader(slot, 'left', i, left.length))}
          {right.map((slot, i) => leader(slot, 'right', i, right.length))}
        </svg>
      </div>
      <div className="winsp-side">{right.map((slot, i) => renderSlot(slot, 'right', i, right.length))}</div>
    </div> : <p className="winsp-none">This weapon takes no attachments.</p>}
    {readonly ? null : <p className={`winsp-hint${hintTone ? ` winsp-hint-${hintTone}` : ''}`} role="status">{hint}</p>}
    {inner && magazines.length > 0 && <p className="winsp-takes"><b>Takes:</b> {magazines.join(', ')}.</p>}
    {readonly ? null : <section className={`winsp-tray${trayDrop ? ' winsp-tray-open' : ''}${trayDrop && over === 'tray' ? ' winsp-tray-drop' : ''}`} aria-label={trayTitle}
      onDragOver={(event: DragEvent) => { if (!trayDrop) return; if (can) event.preventDefault(); setOver('tray'); }}
      onDragLeave={() => setOver(old => old === 'tray' ? '' : old)}
      onDrop={(event: DragEvent) => { event.preventDefault(); if (drag?.kind === 'remove') remove(drag.slot); endDrag(); }}>
      <h2>{trayTitle} <small>{trayDrop ? 'Drop here to remove it.' : 'From your hands, pockets or bags. Removed parts go to a free hand or a bag.'}</small></h2>
      {parts.length ? <ul className={inner ? 'winsp-parts winsp-parts-wide' : 'winsp-parts'}>{parts.map(renderPart)}</ul>
        : <p className="winsp-none">{inner ? 'You carry no parts for this weapon.' : 'You carry no attachments.'}</p>}
    </section>}
    {!readonly && !inner && (data as Record<string, unknown>).presets !== undefined && <section className="winsp-tray" aria-label="Weapon Presets">
      <h2>Weapon Presets <small>Save or apply named attachment builds.</small></h2>
      <div style={{ display: 'flex', gap: '6px', marginBottom: '6px' }}>
        <input
          type="text"
          value={presetName}
          placeholder="Preset name..."
          aria-label="Preset name"
          onChange={e => setPresetName(e.target.value)}
        />
        <Button disabled={!can || !presetName.trim()} onClick={() => { act('save_preset', { name: presetName.trim() }); setPresetName(''); }}>Save Preset</Button>
      </div>
      {presets.length > 0 && <ul className="winsp-parts">
        {presets.map((p, i) => {
          const pname = str(p.name);
          return <li key={i} className="winsp-part">
            <span className="winsp-part-name"><strong>{pname}</strong> <small>{str(p.summary)}</small></span>
            <span className="winsp-part-actions">
              <Button disabled={!can} onClick={() => act('apply_preset', { name: pname })}>Apply</Button>
              <Button disabled={!can} onClick={() => act('delete_preset', { name: pname })}>Delete</Button>
            </span>
          </li>;
        })}
      </ul>}
    </section>}
  </div>;
}
