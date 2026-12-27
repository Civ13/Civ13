import { useEffect, useRef, useState } from 'react';
import type { Params } from '../../types';
import type { GameCommand, GameEvent, GameView } from './types';

export type WsStatus = 'idle' | 'connecting' | 'connected' | 'reconnecting' | 'error';

export type MtgTransport = {
  mode: 'tgui' | 'ws';
  wsStatus: WsStatus;
  sendCommand: (command: GameCommand) => void;
  refresh: () => void;
  mintTicket: () => void;
  createMatch: (mode: 'practice' | 'table') => void;
  joinMatch: () => void;
  spectateMatch: () => void;
};

type WsOptions = {
  wsUrl?: string | null;
  matchId?: string | null;
  sessionTicket?: string | null;
  onView: (view: GameView) => void;
  onEvents: (events: GameEvent[]) => void;
  onError?: (message: string) => void;
};

function isSafeWsUrl(url: string): boolean {
  return /^wss?:\/\/[^\s"'<>]+$/i.test(url);
}

/**
 * Dual transport hook:
 * - Phase 1 (default in BYOND TGUI): sends typed actions through BYOND `act()`.
 * - Phase 2 / Direct Browser: when `wsUrl` + `sessionTicket` + `matchId` are present,
 *   upgrades to a direct WebSocket connection to `mtgpocket-server` (`WS /ws/v1/matches/{id}`).
 */
export function useMtgTransport(
  act: (action: string, params?: Params) => void,
  interactive: boolean,
  wsOptions: WsOptions,
): MtgTransport {
  const { wsUrl, matchId, sessionTicket, onView, onEvents, onError } = wsOptions;
  const [wsStatus, setWsStatus] = useState<WsStatus>('idle');
  const socketRef = useRef<WebSocket | null>(null);
  const callbacksRef = useRef({ onView, onEvents, onError });
  callbacksRef.current = { onView, onEvents, onError };

  const canConnectWs = Boolean(
    typeof WebSocket !== 'undefined' &&
    wsUrl &&
    matchId &&
    sessionTicket &&
    isSafeWsUrl(wsUrl),
  );

  useEffect(() => {
    if (!canConnectWs || !wsUrl || !matchId || !sessionTicket) {
      setWsStatus('idle');
      return;
    }

    let cancelled = false;
    let reconnectTimer: ReturnType<typeof setTimeout> | null = null;
    let attempts = 0;

    const connect = () => {
      if (cancelled) return;
      setWsStatus(attempts === 0 ? 'connecting' : 'reconnecting');
      const sep = wsUrl.includes('?') ? '&' : '?';
      const target = `${wsUrl}${sep}ticket=${encodeURIComponent(sessionTicket)}`;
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
        try {
          const msg = JSON.parse(event.data) as {
            type?: string;
            view?: GameView;
            events?: GameEvent[];
            error?: string;
            message?: string;
          };
          if (msg.view) callbacksRef.current.onView(msg.view);
          if (Array.isArray(msg.events) && msg.events.length) callbacksRef.current.onEvents(msg.events);
          if (msg.type === 'error' && (msg.message || msg.error)) {
            callbacksRef.current.onError?.(msg.message ?? msg.error ?? 'Command rejected');
          }
        } catch {
          callbacksRef.current.onError?.('Received malformed update from match server.');
        }
      };

      ws.onerror = () => {
        if (!cancelled) setWsStatus('error');
      };

      ws.onclose = () => {
        if (socketRef.current === ws) socketRef.current = null;
        if (cancelled) return;
        attempts += 1;
        if (attempts <= 5) {
          setWsStatus('reconnecting');
          reconnectTimer = setTimeout(connect, Math.min(5000, 500 * attempts));
        } else {
          setWsStatus('error');
        }
      };
    };

    connect();
    return () => {
      cancelled = true;
      if (reconnectTimer) clearTimeout(reconnectTimer);
      if (socketRef.current) {
        socketRef.current.close();
        socketRef.current = null;
      }
    };
  }, [canConnectWs, wsUrl, matchId, sessionTicket]);

  const sendCommand = (command: GameCommand) => {
    if (!interactive) return;
    const ws = socketRef.current;
    if (ws && ws.readyState === WebSocket.OPEN) {
      ws.send(JSON.stringify({ type: 'command', command }));
      return;
    }
    act('command', { payload: JSON.stringify(command) });
  };

  return {
    mode: wsStatus === 'connected' ? 'ws' : 'tgui',
    wsStatus,
    sendCommand,
    refresh: () => {
      if (!interactive) return;
      const ws = socketRef.current;
      if (ws && ws.readyState === WebSocket.OPEN) {
        ws.send(JSON.stringify({ type: 'sync' }));
        return;
      }
      act('refresh');
    },
    mintTicket: () => {
      if (interactive) act('mint_ticket');
    },
    createMatch: mode => {
      if (interactive) act('create_match', { value: mode });
    },
    joinMatch: () => {
      if (interactive) act('join_match');
    },
    spectateMatch: () => {
      if (interactive) act('spectate');
    },
  };
}
