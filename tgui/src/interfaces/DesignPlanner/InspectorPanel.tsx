import { NoticeBox } from 'tgui-core/components';
import { list, str } from '../common';
import { Pill, type Tone } from '../kit';
import type { PlannerCheckFinding, PlannerFigureRow } from './types';

export type InspectorPanelProps = {
  figures?: PlannerFigureRow[];
  checks?: PlannerCheckFinding[];
  activeCheckIndex: number | null;
  onFocusCheck: (finding: PlannerCheckFinding, index: number) => void;
  onClearCheckFocus: () => void;
};

const VALID_TONES = new Set<Tone>(['plain', 'good', 'warn', 'info', 'ready', 'progress', 'muted']);

function levelMeta(rawLevel: unknown): { level: 'error' | 'warning' | 'note'; badge: string; label: string; tone: Tone } {
  const norm = str(rawLevel).toLowerCase();
  if (norm === 'error') return { level: 'error', badge: '[!]', label: 'Error', tone: 'warn' };
  if (norm === 'warning') return { level: 'warning', badge: '[~]', label: 'Warning', tone: 'progress' };
  return { level: 'note', badge: '[i]', label: 'Note', tone: 'info' };
}

export function InspectorPanel(props: InspectorPanelProps) {
  const { figures, checks, activeCheckIndex, onFocusCheck, onClearCheckFocus } = props;
  const figureRows = list(figures);
  const checkRows = list(checks);

  const errorCount = checkRows.filter(c => str(c.level).toLowerCase() === 'error').length;
  const warningCount = checkRows.filter(c => str(c.level).toLowerCase() === 'warning').length;

  return (
    <div className="dp-inspector">
      <section className="dp-card" aria-label="Figures">
        <h2>Figures</h2>
        {figureRows.length > 0 ? (
          <table className="kit-table dp-figures-table" aria-label="Design figures">
            <thead>
              <tr>
                <th scope="col">Metric</th>
                <th scope="col" className="kit-right">
                  Value
                </th>
              </tr>
            </thead>
            <tbody>
              {figureRows.map((row, i) => {
                const rawTone = str(row.tone) as Tone;
                const valueText = row.unit ? `${str(row.value)} ${str(row.unit)}` : str(row.value);
                return (
                  <tr key={`${str(row.label)}-${i}`}>
                    <th scope="row">
                      <span>{str(row.label)}</span>
                      {row.detail ? <small className="dp-figure-detail">{str(row.detail)}</small> : null}
                    </th>
                    <td className="kit-right">
                      {VALID_TONES.has(rawTone) ? <Pill tone={rawTone}>{valueText}</Pill> : <strong>{valueText}</strong>}
                    </td>
                  </tr>
                );
              })}
            </tbody>
          </table>
        ) : (
          <NoticeBox>No figures calculated yet. Press Check to evaluate the drawing.</NoticeBox>
        )}
      </section>

      <section className="dp-card dp-checks-card" aria-label="Design checks">
        <div className="dp-panel-head">
          <h2>Checks</h2>
          <span className="dp-check-counts">
            {errorCount > 0 ? <Pill tone="warn">{errorCount} {errorCount === 1 ? 'error' : 'errors'}</Pill> : null}
            {warningCount > 0 ? <Pill tone="progress">{warningCount} {warningCount === 1 ? 'warning' : 'warnings'}</Pill> : null}
            {errorCount === 0 && warningCount === 0 && checkRows.length === 0 ? <Pill tone="good">Clear</Pill> : null}
          </span>
        </div>

        {checkRows.length > 0 ? (
          <ul className="dp-check-list" role="list" aria-label="Findings">
            {checkRows.map((finding, i) => {
              const meta = levelMeta(finding.level);
              const cells = list(finding.cells).map(str).filter(Boolean);
              const deckVal = finding.deck !== undefined && finding.deck !== null && finding.deck !== '' ? str(finding.deck) : '';
              const active = activeCheckIndex === i;
              return (
                <li key={i} className={`dp-check dp-check-${meta.level}${active ? ' dp-check-active' : ''}`}>
                  <button
                    type="button"
                    className="dp-check-btn"
                    aria-pressed={active}
                    onClick={() => {
                      if (active) onClearCheckFocus();
                      else onFocusCheck(finding, i);
                    }}
                  >
                    <span className="dp-check-head">
                      <span className="dp-check-badge" aria-hidden="true">
                        {meta.badge}
                      </span>
                      <strong>{meta.label}</strong>
                      {deckVal ? <span className="dp-check-meta">Deck {deckVal}</span> : null}
                      {cells.length > 0 ? (
                        <span className="dp-check-meta">
                          {cells.length} {cells.length === 1 ? 'cell' : 'cells'}
                        </span>
                      ) : null}
                    </span>
                    <span className="dp-check-text">{str(finding.text)}</span>
                  </button>
                </li>
              );
            })}
          </ul>
        ) : (
          <p className="dp-hint">No design findings reported.</p>
        )}
      </section>
    </div>
  );
}
