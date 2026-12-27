import { Button, NoticeBox } from 'tgui-core/components';
import { MtgHome } from './home';
import type { MtgArenaData, TableView } from './types';

function tableTitle(table: TableView): string {
  const names = (table.players ?? []).map(player => player.name || 'Player');
  if (table.stage === 'waiting') return `${names[0] ?? 'Someone'} waits for another player`;
  return names.join(' against ');
}

type Act = (action: string, params?: { value?: string; payload?: string }) => void;

/** The tables where someone waits or plays, with what this player can do at each. */
export function TableList({ data, closed, act }: { data: MtgArenaData; closed: boolean; act: Act }) {
  const tables = data.tables ?? [];
  return (
    <>
      <h3>Tables</h3>
      {tables.length === 0 ? <p>Nobody is playing right now.</p> : (
        <div className="mtg-table-list">
          {tables.map(table => {
            const id = table.matchId;
            if (!id) return null;
            const yours = typeof table.yourSeat === 'number';
            return (
              <div key={id} className="mtg-table-row">
                <span>{tableTitle(table)}</span>
                {yours
                  ? <Button disabled={closed} onClick={() => act('join_match', { value: id })}>Return to your table</Button>
                  : table.joinable
                    ? <Button disabled={closed || Boolean(data.isGuest)} onClick={() => act('join_match', { value: id })}>Join</Button>
                    : <Button disabled={closed} onClick={() => act('spectate', { value: id })}>Watch</Button>}
              </div>
            );
          })}
        </div>
      )}
    </>
  );
}

/** What is shown while no game is open: the tables, and how to start one. */
export function MtgLobby({ data, interactive, act }: {
  data: MtgArenaData;
  interactive: boolean;
  act: Act;
}) {
  const closed = !interactive || Boolean(data.offline);
  const guest = Boolean(data.isGuest);
  if (data.pocket?.home && !guest) return <MtgHome data={data} pocket={data.pocket} home={data.pocket.home} interactive={interactive} act={act} />;
  return (
    <div className="mtg-lobby">
      <h2>{data.tableName || 'MTGPocket Arena'}</h2>
      {data.statusMessage || data.offline ? <NoticeBox>{data.statusMessage || 'The card game is not available right now. Try again in a moment.'}</NoticeBox> : null}
      <p>Play Magic: The Gathering with a ready-made deck, alone against the practice bot or with another player.</p>
      {data.isGuest ? <p>Guest accounts can play practice games only. Sign in with your BYOND key or Discord to collect cards.</p> : null}
      <div className="mtg-controls">
        <Button disabled={closed} onClick={() => act('create_match', { value: 'practice' })}>Start a practice game</Button>
        <Button disabled={closed || Boolean(data.isGuest)} onClick={() => act('create_match', { value: 'table' })}>Open a table for two</Button>
        <Button disabled={!interactive} onClick={() => act('refresh')}>Refresh</Button>
      </div>
      <TableList data={data} closed={closed} act={act} />
    </div>
  );
}
