import { useState } from 'react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { cleanup, fireEvent, render, screen } from '@testing-library/react';
import { Window } from './layouts';
import { ResizeHandles, TitleBar, TitleBarSlot, useNativeTitleBar, winget } from './titlebar';

afterEach(() => { cleanup(); delete (window as { cef_to_byond?: unknown }).cef_to_byond; });

function capture() {
  const urls: URL[] = [];
  (window as { cef_to_byond?: unknown }).cef_to_byond = (url: string) => { urls.push(new URL(url)); };
  return urls;
}

function Native({ id, own }: { id: string; own: boolean }) { useNativeTitleBar(id, own); return null; }

describe('window title bar', () => {
  it('hides BYOND\'s bar only while the window draws its own, and gives it back', () => {
    const urls = capture();
    const view = render(<Native id="w1" own={false} />);
    expect(urls).toHaveLength(0);
    view.rerender(<Native id="w1" own />);
    expect(urls.map(url => [url.host, url.searchParams.get('id'), url.searchParams.get('titlebar'), url.searchParams.get('can-resize')])).toEqual([['winset', 'w1', 'false', 'false']]);
    view.rerender(<Native id="w1" own />);
    view.rerender(<Native id="w1" own={false} />);
    expect(urls.map(url => url.searchParams.get('titlebar'))).toEqual(['false', 'true']);
  });

  it('shows the title and status, and closes through the server', () => {
    const close = vi.fn();
    render(<TitleBar title="Integrated Circuit" status={1} windowId="w1" onSlot={() => {}} onClose={close} />);
    expect(screen.getByRole('heading', { name: 'Integrated Circuit' })).toBeTruthy();
    expect(screen.getByRole('img', { name: 'Read-only' })).toBeTruthy();
    fireEvent.click(screen.getByRole('button', { name: 'Close' }));
    expect(close).toHaveBeenCalledOnce();
  });

  it('moves the window by the distance the pointer travels from where BYOND says it is', async () => {
    const urls = capture();
    const frames: FrameRequestCallback[] = [];
    vi.spyOn(window, 'requestAnimationFrame').mockImplementation(callback => { frames.push(callback); return frames.length; });
    render(<TitleBar title="Moving" status={2} windowId="w1" onSlot={() => {}} onClose={() => {}} />);
    const bar = screen.getByRole('heading', { name: 'Moving' }).parentElement!;
    fireEvent.pointerDown(bar, { button: 0, pointerId: 1, isPrimary: true, screenX: 100, screenY: 50 });
    const ask = urls.at(-1)!;
    expect([ask.host, ask.searchParams.get('property')]).toEqual(['winget', 'pos']);
    (window as unknown as Record<string, (props: unknown) => void>)[ask.searchParams.get('callback')!]({ pos: { x: 300, y: 200 } });
    await Promise.resolve();
    fireEvent.pointerMove(bar, { pointerId: 1, screenX: 130, screenY: 40 });
    frames.splice(0).forEach(frame => frame(0));
    expect(urls.at(-1)!.searchParams.get('pos')).toBe('330,190');
    fireEvent.pointerUp(bar, { pointerId: 1, screenX: 130, screenY: 40 });
    fireEvent.pointerMove(bar, { pointerId: 1, screenX: 500, screenY: 500 });
    frames.splice(0).forEach(frame => frame(0));
    expect(urls.at(-1)!.searchParams.get('pos')).toBe('330,190');
    vi.restoreAllMocks();
  });

  it.each(['drag', 'resize'])('keeps the final %s coordinates when winget replies out of order', async kind => {
    const urls = capture();
    const frames: FrameRequestCallback[] = [];
    const animation = vi.spyOn(window, 'requestAnimationFrame').mockImplementation(callback => frames.push(callback));
    try {
      const view = render(<><TitleBar title="Panel" windowId="w1" onSlot={() => {}} onClose={() => {}} /><ResizeHandles windowId="w1" /></>);
      const handle = kind === 'drag' ? screen.getByRole('heading').parentElement! : view.container.querySelector('.civ13-resize--se')!;
      const property = kind === 'drag' ? 'pos' : 'size';
      const pointer = (x: number) => ({ button: 0, pointerId: 1, isPrimary: true, screenX: x, screenY: 50 });
      const gesture = (start: number) => {
        fireEvent.pointerDown(handle, pointer(start));
        const ask = urls.at(-1)!;
        fireEvent.pointerMove(handle, pointer(start + 5));
        fireEvent.pointerUp(handle, pointer(start + 10));
        return async (x: number) => {
          (window as unknown as Record<string, (props: unknown) => void>)[ask.searchParams.get('callback')!]({ [property]: { x, y: 200 } });
          await Promise.resolve();
          frames.splice(0).forEach(frame => frame(0));
        };
      };
      const first = gesture(20);
      const second = gesture(80);
      await second(400);
      await first(300);
      expect(urls.filter(url => url.host === 'winset').map(url => url.searchParams.get(property)))
        .toEqual([kind === 'drag' ? '410,200' : '410x200']);
    } finally {
      animation.mockRestore();
    }
  });

  it.each(['drag', 'resize'])('resumes a %s from the destination geometry when display scale changes', async kind => {
    const urls = capture();
    const view = render(<><TitleBar title="Panel" windowId="w1" onSlot={() => {}} onClose={() => {}} /><ResizeHandles windowId="w1" /></>);
    const handle = kind === 'drag' ? screen.getByRole('heading').parentElement! : view.container.querySelector('.civ13-resize--se')!;
    const property = kind === 'drag' ? 'pos' : 'size';
    const pointer = (x: number, y: number) => ({ button: 0, pointerId: 1, isPrimary: true, screenX: x, screenY: y });
    try {
      vi.stubGlobal('devicePixelRatio', 1);
      fireEvent.pointerDown(handle, pointer(700, 150));
      const original = urls.at(-1)!;
      vi.stubGlobal('devicePixelRatio', 2);
      fireEvent.pointerMove(handle, pointer(400, 100));
      const destination = urls.at(-1)!;
      expect(destination).not.toBe(original);
      fireEvent.pointerUp(handle, pointer(422, 111));
      const callbacks = window as unknown as Record<string, (props: unknown) => void>;
      callbacks[destination.searchParams.get('callback')!]({ [property]: { x: 800, y: 600 } });
      callbacks[original.searchParams.get('callback')!]({ [property]: { x: 300, y: 200 } });
      await new Promise(resolve => window.requestAnimationFrame(() => window.requestAnimationFrame(resolve)));
      expect(urls.filter(url => url.host === 'winset').map(url => url.searchParams.get(property)))
        .toEqual([kind === 'drag' ? '844,622' : '844x622']);
    } finally {
      vi.unstubAllGlobals();
    }
  });

  it('drops a pending position write if the native display scale changes after release', async () => {
    const urls = capture();
    render(<TitleBar title="Panel" windowId="w1" onSlot={() => {}} onClose={() => {}} />);
    const handle = screen.getByRole('heading').parentElement!;
    const pointer = { button: 0, pointerId: 1, isPrimary: true, screenX: 50, screenY: 40 };
    try {
      vi.stubGlobal('devicePixelRatio', 1);
      fireEvent.pointerDown(handle, pointer);
      fireEvent.pointerUp(handle, { ...pointer, screenX: 70 });
      vi.stubGlobal('devicePixelRatio', 2);
      const reply = urls[0].searchParams.get('callback')!;
      (window as unknown as Record<string, (props: unknown) => void>)[reply]({ pos: { x: 300, y: 200 } });
      await new Promise(resolve => window.requestAnimationFrame(() => window.requestAnimationFrame(resolve)));
      expect(urls.map(url => url.host)).toEqual(['winget']);
    } finally {
      vi.unstubAllGlobals();
    }
  });

  it('completes a released drag while a resize is waiting for its own reply', async () => {
    const urls = capture();
    const view = render(<><TitleBar title="Panel" windowId="w1" onSlot={() => {}} onClose={() => {}} /><ResizeHandles windowId="w1" /></>);
    const drag = screen.getByRole('heading').parentElement!;
    const resize = view.container.querySelector('.civ13-resize--se')!;
    const start = { button: 0, pointerId: 1, isPrimary: true, screenX: 30, screenY: 20 };
    for (const handle of [drag, resize]) {
      fireEvent.pointerDown(handle, start);
      fireEvent.pointerUp(handle, { ...start, screenX: 48, screenY: 16 });
    }
    for (const ask of [...urls].reverse()) {
      const property = ask.searchParams.get('property')!;
      (window as unknown as Record<string, (props: unknown) => void>)[ask.searchParams.get('callback')!]({ [property]: { x: 300, y: 200 } });
    }
    await Promise.resolve();
    await new Promise(resolve => window.requestAnimationFrame(resolve));
    expect(urls.filter(url => url.host === 'winset').map(url => url.searchParams.get('size') ?? url.searchParams.get('pos')))
      .toEqual(['318x196', '318,196']);
  });

  it.each(['pointercancel', 'lostpointercapture'])('ignores a late position reply after %s', async type => {
    const urls = capture();
    render(<TitleBar title="Panel" windowId="w1" onSlot={() => {}} onClose={() => {}} />);
    const bar = screen.getByRole('heading').parentElement!;
    const pointer = { button: 0, isPrimary: true, pointerId: 1, screenX: 50, screenY: 50 };
    fireEvent.pointerDown(bar, pointer);
    const ask = urls.at(-1)!;
    fireEvent.pointerMove(bar, { ...pointer, screenX: 80 });
    fireEvent(bar, new PointerEvent(type, { ...pointer, bubbles: true }));
    (window as unknown as Record<string, (props: unknown) => void>)[ask.searchParams.get('callback')!]({ pos: { x: 300, y: 200 } });
    await new Promise(resolve => window.requestAnimationFrame(resolve));
    expect(urls.map(url => url.host)).toEqual(['winget']);
  });

  it('does not start a drag from a button in the bar', () => {
    const urls = capture();
    render(<TitleBar title="Buttons" status={2} windowId="w1" onSlot={() => {}} onClose={() => {}} />);
    fireEvent.pointerDown(screen.getByRole('button', { name: 'Close' }), { button: 0, pointerId: 1, isPrimary: true });
    expect(urls).toHaveLength(0);
  });

  it('ignores a winget answer without the property', async () => {
    capture();
    const answer = winget('w1', 'size');
    const name = Object.keys(window).find(key => key.startsWith('civ13Winget'))!;
    (window as unknown as Record<string, (props: unknown) => void>)[name]({});
    await expect(answer).resolves.toBeNull();
  });

  it('puts a layout\'s buttons in the title bar when the window has one', () => {
    function Harness({ own }: { own: boolean }) {
      const [slot, setSlot] = useState<HTMLElement | null>(null);
      return <TitleBarSlot.Provider value={own ? slot : null}>
        <TitleBar title="Circuit" status={2} windowId="w1" onSlot={setSlot} onClose={() => {}} />
        <Window buttons={<button type="button">Save</button>}><p>canvas</p></Window>
      </TitleBarSlot.Provider>;
    }
    const view = render(<Harness own />);
    expect(screen.getByRole('button', { name: 'Save' }).closest('.civ13-titlebar')).toBeTruthy();
    view.rerender(<Harness own={false} />);
    expect(screen.getByRole('button', { name: 'Save' }).closest('.civ13-titlebar')).toBeNull();
    expect(screen.getByRole('button', { name: 'Save' }).closest('.wiremod-window__buttons')).toBeTruthy();
  });
});
