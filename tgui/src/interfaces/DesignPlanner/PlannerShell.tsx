import { useEffect, useState, type ReactNode } from 'react';
import { Button } from 'tgui-core/components';
import { list, str } from '../common';
import { Pill } from '../kit';
import {
  resolveActiveLayers,
  type DesignPlannerCatalog,
  type PlannerDomainAction,
  type PlannerLayerId,
  type PlannerPreset,
} from './types';

export type PlannerShellProps = {
  catalog?: DesignPlannerCatalog;
  name: string;
  code: string;
  dirty: boolean;
  interactive: boolean;
  canUndo: boolean;
  canRedo: boolean;
  layers: Record<PlannerLayerId, boolean>;
  statusText: string;
  readOnlyReason?: string;
  onNameChange: (name: string) => void;
  onSelectPreset: (preset: PlannerPreset) => void;
  onUndo: () => void;
  onRedo: () => void;
  onSave: () => void;
  onPreview: () => void;
  onImportCode: (code: string) => void;
  onExportCode: () => void;
  onToggleLayer: (id: PlannerLayerId) => void;
  onDomainAction: (action: PlannerDomainAction) => void;
  palette: ReactNode;
  viewport: ReactNode;
  inspector: ReactNode;
};

export function PlannerShell(props: PlannerShellProps) {
  const {
    catalog,
    name,
    code,
    dirty,
    interactive,
    canUndo,
    canRedo,
    layers,
    statusText,
    readOnlyReason,
    onNameChange,
    onSelectPreset,
    onUndo,
    onRedo,
    onSave,
    onPreview,
    onImportCode,
    onExportCode,
    onToggleLayer,
    onDomainAction,
    palette,
    viewport,
    inspector,
  } = props;

  const [codeModal, setCodeModal] = useState<'import' | 'export' | null>(null);
  const [importDraft, setImportDraft] = useState('');
  const [copyMessage, setCopyMessage] = useState('');
  const [selectedPresetId, setSelectedPresetId] = useState('');

  const presets = list(catalog?.presets);
  const domainActions = list(catalog?.domain_actions);
  const activeLayers = resolveActiveLayers(catalog);
  const codeMax = Number(catalog?.code_max) > 0 ? Number(catalog?.code_max) : 16000;

  useEffect(() => {
    const onKeyDown = (event: KeyboardEvent) => {
      if (event.key === 'Escape' && codeModal) {
        event.preventDefault();
        setCodeModal(null);
        return;
      }
      if (!interactive || codeModal) return;
      const target = event.target as HTMLElement | null;
      if (target && /^(INPUT|TEXTAREA|SELECT)$/.test(target.tagName)) return;
      if ((event.ctrlKey || event.metaKey) && !event.altKey) {
        const lower = event.key.toLowerCase();
        if (lower === 'z' && !event.shiftKey && canUndo) {
          event.preventDefault();
          onUndo();
        } else if ((lower === 'y' || (lower === 'z' && event.shiftKey)) && canRedo) {
          event.preventDefault();
          onRedo();
        } else if (lower === 's') {
          event.preventDefault();
          onSave();
        }
      }
    };
    document.addEventListener('keydown', onKeyDown);
    return () => document.removeEventListener('keydown', onKeyDown);
  }, [interactive, codeModal, canUndo, canRedo, onUndo, onRedo, onSave]);

  const openExport = () => {
    setCopyMessage('');
    setCodeModal('export');
    onExportCode();
  };

  const openImport = () => {
    setImportDraft('');
    setCopyMessage('');
    setCodeModal('import');
  };

  const copyExportCode = async () => {
    if (!code) {
      setCopyMessage('Nothing to copy yet.');
      return;
    }
    try {
      await navigator.clipboard?.writeText(code);
      setCopyMessage('Design code copied.');
    } catch {
      setCopyMessage('Select the text and copy it manually.');
    }
  };

  const submitImport = () => {
    const cleaned = importDraft.trim();
    if (!cleaned) {
      setCopyMessage('Paste a design code first.');
      return;
    }
    onImportCode(cleaned);
    setCodeModal(null);
  };

  return (
    <div className="dp-root" data-kind={str(catalog?.kind)}>
      {readOnlyReason ? (
        <p className="dp-readonly" role="note">
          <Pill tone="info">Read-only</Pill> <span>{readOnlyReason}</span>
        </p>
      ) : null}

      <header className="dp-topbar" aria-label="Planner controls">
        <div className="dp-topbar-group dp-topbar-identity">
          <label className="dp-field dp-name-field">
            <span>Name</span>
            <input
              type="text"
              aria-label="Design name"
              maxLength={40}
              disabled={!interactive}
              value={name}
              onChange={event => onNameChange(event.target.value)}
            />
          </label>
          {presets.length > 0 && (
            <label className="dp-field dp-preset-field">
              <span>Preset</span>
              <select
                aria-label="Load preset or example"
                disabled={!interactive}
                value={selectedPresetId}
                onChange={event => {
                  const chosenId = event.target.value;
                  setSelectedPresetId('');
                  const preset = presets.find((p, i) => str(p.id ?? i) === chosenId);
                  if (preset) onSelectPreset(preset);
                }}
              >
                <option value="">Load example...</option>
                {presets.map((preset, i) => {
                  const id = str(preset.id ?? i);
                  return (
                    <option key={id} value={id}>
                      {str(preset.name) || `Preset ${i + 1}`}
                    </option>
                  );
                })}
              </select>
            </label>
          )}
        </div>

        <div className="dp-topbar-group dp-topbar-history" role="group" aria-label="Edit history">
          <Button disabled={!interactive || !canUndo} onClick={onUndo}>
            Undo
          </Button>
          <Button disabled={!interactive || !canRedo} onClick={onRedo}>
            Redo
          </Button>
        </div>

        <div className="dp-topbar-group dp-topbar-io" role="group" aria-label="Design code and save">
          <Button disabled={!interactive} onClick={openImport}>
            Import
          </Button>
          <Button onClick={openExport}>Export</Button>
          <Button disabled={!interactive} onClick={onPreview}>
            Check
          </Button>
          <Button className="dp-primary" disabled={!interactive} onClick={onSave}>
            Save
          </Button>
          <Pill tone={dirty ? 'warn' : 'good'} className="dp-dirty-badge">
            {dirty ? 'Unsaved changes' : 'Saved'}
          </Pill>
        </div>

        {domainActions.length > 0 && (
          <div className="dp-topbar-group dp-topbar-domain" role="group" aria-label="Domain tools">
            {domainActions.map((action, i) => (
              <Button
                key={str(action.id ?? i)}
                disabled={!interactive || !!action.disabled}
                selected={!!action.active}
                onClick={() => onDomainAction(action)}
              >
                {str(action.label) || str(action.id)}
              </Button>
            ))}
          </div>
        )}
      </header>

      <div className="dp-layerbar" role="toolbar" aria-label="Layer visibility">
        <span className="dp-layerbar-label">Layers</span>
        {activeLayers.map(layer => {
          const on = !!layers[layer.id];
          return (
            <button
              key={layer.id}
              type="button"
              className={`dp-layer-btn${on ? ' dp-layer-btn-on' : ''}`}
              aria-pressed={on}
              title={layer.title}
              onClick={() => onToggleLayer(layer.id)}
            >
              <span className="dp-layer-dot" aria-hidden="true">
                {on ? '●' : '○'}
              </span>
              <span>{layer.label}</span>
            </button>
          );
        })}
        {statusText ? (
          <span className="dp-status" role="status">
            {statusText}
          </span>
        ) : null}
      </div>

      <div className="dp-workspace">
        <aside className="dp-col dp-col-palette" aria-label="Parts palette">
          {palette}
        </aside>
        <section className="dp-col dp-col-viewport" aria-label={str(catalog?.title) || 'Design viewport'}>
          {viewport}
        </section>
        <aside className="dp-col dp-col-inspector" aria-label="Figures and checks">
          {inspector}
        </aside>
      </div>

      {codeModal ? (
        <div className="modal-backdrop" role="presentation" onClick={() => setCodeModal(null)}>
          <div
            className="detail-modal dp-code-modal"
            role="dialog"
            aria-modal="true"
            aria-label={codeModal === 'import' ? 'Import design code' : 'Export design code'}
            onClick={event => event.stopPropagation()}
          >
            <h2>{codeModal === 'import' ? 'Import design code' : 'Export design code'}</h2>
            <p className="dp-hint">
              {codeModal === 'import'
                ? `Paste a design code${catalog?.code_prefix ? ` (${str(catalog.code_prefix)}/...)` : ''}. It replaces the current drawing.`
                : 'Copy this design code to share or import on another sheet.'}
            </p>
            <textarea
              aria-label={codeModal === 'import' ? 'Design code to import' : 'Exported design code'}
              className="dp-code-box"
              rows={5}
              maxLength={codeMax}
              readOnly={codeModal === 'export'}
              value={codeModal === 'export' ? code : importDraft}
              onChange={event => setImportDraft(event.target.value)}
            />
            {copyMessage ? (
              <p className="dp-hint" role="status">
                {copyMessage}
              </p>
            ) : null}
            <div className="dp-modal-actions">
              {codeModal === 'import' ? (
                <Button className="dp-primary" disabled={!interactive} onClick={submitImport}>
                  Load code
                </Button>
              ) : (
                <Button className="dp-primary" onClick={copyExportCode}>
                  Copy code
                </Button>
              )}
              <Button onClick={() => setCodeModal(null)}>Close</Button>
            </div>
          </div>
        </div>
      ) : null}
    </div>
  );
}
