import { useEffect, useRef, useState } from 'react';
import type { Params } from '../../types';
import type { GameCommand, GameView } from './types';

export type WsStatus = 'idle' | 'connecting' | 'connected' | 'reconnecting';

export type MtgTransport = {
  wsStatus: WsStatus;
  sendCommand: (command: GameCommand) => void;
};

type WsOptions = {
  wsUrl?: string | null;
  onView: (view: GameView) => void;
  onError: (message: string) => void;
  onClosed: () => void;
};

const PING_EVERY = 25_000;
const REFRESH_EVERY = 4_000;
const LONGEST_WAIT = 10_000;

function isSafeWsUrl(url: string): boolean {
  return /^wss?:\/\/[^\s"'<>]+$/i.test(url);
}

/**
 * Sends moves and receives the game. Inside the game everything goes through
 * act() and the server refreshes the window. In a browser the page names a
 * WebSocket; until it is connected, act() is used there as well.
 */
export function useMtgTransport(
  act: (action: string, params?: Params) => void,
  interactive: boolean,
  { wsUrl, onView, onError, onClosed }: WsOptions,
): MtgTransport {
  const [wsStatus, setWsStatus] = useState<WsStatus>('idle');
  const socketRef = useRef<WebSocket | null>(null);
  const latest = useRef({ onView, onError, onClosed, act });
  latest.current = { onView, onError, onClosed, act };
  const target = typeof WebSocket !== 'undefined' && wsUrl && isSafeWsUrl(wsUrl) ? wsUrl : null;

  useEffect(() => {
    if (!target) {
      setWsStatus('idle');
      return;
    }
    let cancelled = false;
    let retry: ReturnType<typeof setTimeout> | undefined;
    let attempts = 0;

    const connect = () => {
      if (cancelled) return;
      setWsStatus(attempts === 0 ? 'connecting' : 'reconnecting');
      const ws = new WebSocket(target);
      socketRef.current = ws;
      ws.onopen = () => {
        if (cancelled) {
          ws.close();
          return;
        }
        attempts = 0;
        setWsStatus('connected');
      };
      ws.onmessage = event => {
        if (cancelled || typeof event.data !== 'string') return;
        let message: { type?: string; view?: GameView; error?: string };
        try {
          message = JSON.parse(event.data);
        } catch {
          return;
        }
        if (message.type === 'closed') latest.current.onClosed();
        if (message.view) latest.current.onView(message.view);
        if (message.type === 'error' && message.error) latest.current.onError(message.error);
      };
      ws.onclose = () => {
        if (socketRef.current === ws) socketRef.current = null;
        if (cancelled) return;
        attempts += 1;
        setWsStatus('reconnecting');
        retry = setTimeout(connect, Math.min(LONGEST_WAIT, 500 * attempts));
      };
    };

    connect();
    const ping = setInterval(() => {
      if (socketRef.current?.readyState === WebSocket.OPEN) socketRef.current.send(JSON.stringify({ type: 'ping' }));
    }, PING_EVERY);
    // Without a connection the other player's moves are fetched.
    const refresh = setInterval(() => {
      if (socketRef.current?.readyState !== WebSocket.OPEN) latest.current.act('refresh');
    }, REFRESH_EVERY);
    return () => {
      cancelled = true;
      clearTimeout(retry);
      clearInterval(ping);
      clearInterval(refresh);
      socketRef.current?.close();
      socketRef.current = null;
    };
  }, [target]);

  return {
    wsStatus,
    sendCommand: command => {
      if (!interactive) return;
      const ws = socketRef.current;
      if (ws && ws.readyState === WebSocket.OPEN) {
        ws.send(JSON.stringify({ type: 'command', command }));
        return;
      }
      act('command', { payload: JSON.stringify(command) });
    },
  };
}
