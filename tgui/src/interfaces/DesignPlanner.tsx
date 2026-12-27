import { useEffect, useMemo, useState } from 'react';
import type { ScreenProps } from '../types';
import { list, str } from './common';
import {
  canRedo,
  canUndo,
  createHistory,
  pushHistory,
  redoHistory,
  serializeDraftSignature,
  undoHistory,
  type PlannerHistory,
} from './DesignPlanner/history';
import { InspectorPanel } from './DesignPlanner/InspectorPanel';
import { PalettePanel } from './DesignPlanner/PalettePanel';
import { PlannerShell } from './DesignPlanner/PlannerShell';
import {
  DEFAULT_LAYERS,
  nextDir,
  resolveViewportKind,
  type DesignPlannerData,
  type DesignPlannerState,
  type PlannerCheckFinding,
  type PlannerDomainAction,
  type PlannerLayerId,
  type PlannerPreset,
} from './DesignPlanner/types';
import { ConsistGridViewport } from './DesignPlanner/viewports/ConsistGridViewport';
import { GridCanvasViewport } from './DesignPlanner/viewports/GridCanvasViewport';
import { NodeGraphViewport } from './DesignPlanner/viewports/NodeGraphViewport';
import { RouteSiteViewport } from './DesignPlanner/viewports/RouteSiteViewport';
import { SlotTreeViewport } from './DesignPlanner/viewports/SlotTreeViewport';
import { StackSvgViewport } from './DesignPlanner/viewports/StackSvgViewport';

export type { DesignPlannerData } from './DesignPlanner/types';

function initialStateFrom(data: DesignPlannerData): DesignPlannerState {
  const s = data.state ?? {};
  const defaultDeck = list(data.catalog?.decks)[0]?.id;
  return {
    name: str(s.name || data.catalog?.title || 'Design'),
    code: str(s.code),
    saved_code: str(s.saved_code ?? s.code),
    active_deck: s.active_deck !== undefined ? Number(s.active_deck) : defaultDeck !== undefined ? Number(defaultDeck) : 0,
    lofts: list(s.lofts).map(Number),
    skin: str(s.skin || list(data.catalog?.skins)[0]?.id || ''),
    grid: s.grid,
    consist: s.consist,
    stack: s.stack,
    graph: s.graph,
    route: s.route,
    slots: s.slots,
  };
}

export function DesignPlanner(ui: ScreenProps<DesignPlannerData>) {
  const { data, act, interactive } = ui;
  const catalog = data.catalog;
  const viewportKind = resolveViewportKind(catalog);
  const readOnlyReason = str(data.read_only_reason).trim();
  const canEdit = interactive && !readOnlyReason;

  const snapshotSeed = useMemo(() => initialStateFrom(data), [data]);
  const snapshotKey = `${str(catalog?.kind)}:${Number(data.revision ?? 0)}:${str(data.state?.code)}`;

  const [history, setHistory] = useState<PlannerHistory>(() => createHistory(snapshotSeed));
  const [savedSig, setSavedSig] = useState<string>(() => serializeDraftSignature(snapshotSeed));
  const [selectedPart, setSelectedPart] = useState<string>(() => str(list(catalog?.parts)[0]?.key ?? ''));
  const [hoveredPart, setHoveredPart] = useState<string>('');
  const [direction, setDirection] = useState<number>(1);
  const [layers, setLayers] = useState<Record<PlannerLayerId, boolean>>(() => ({ ...DEFAULT_LAYERS }));
  const [activeCheckIndex, setActiveCheckIndex] = useState<number | null>(null);
  const [highlightedCells, setHighlightedCells] = useState<Set<string>>(() => new Set());
  const [localStatus, setLocalStatus] = useState<string>('');

  // Re-sync local draft only when the server pushes a genuinely new revision/code/kind.
  useEffect(() => {
    const fresh = initialStateFrom(data);
    setHistory(createHistory(fresh));
    setSavedSig(serializeDraftSignature(fresh));
    setSelectedPart(prev => {
      const keys = list(data.catalog?.parts).map(p => str(p.key));
      return keys.includes(prev) ? prev : str(keys[0] ?? '');
    });
    setActiveCheckIndex(null);
    setHighlightedCells(new Set());
    setLocalStatus('');
  }, [snapshotKey]);

  const draft = history.present;
  const dirty = serializeDraftSignature(draft) !== savedSig;

  const commitDraft = (next: DesignPlannerState) => {
    setHistory(prev => pushHistory(prev, next));
    setLocalStatus('Drawing changed locally.');
  };

  const patchDraft = (patch: Partial<DesignPlannerState>) => {
    commitDraft({ ...draft, ...patch });
  };

  // Keyboard shortcut R rotates directional pieces when not typing in an input.
  useEffect(() => {
    const onKeyDown = (event: KeyboardEvent) => {
      if (!canEdit || event.ctrlKey || event.metaKey || event.altKey) return;
      const target = event.target as HTMLElement | null;
      if (target && /^(INPUT|TEXTAREA|SELECT)$/.test(target.tagName)) return;
      if (event.key.toLowerCase() === 'r') {
        const currentPart = list(catalog?.parts).find(p => str(p.key) === selectedPart);
        if (currentPart?.turns) {
          event.preventDefault();
          setDirection(d => nextDir(d));
        }
      }
    };
    document.addEventListener('keydown', onKeyDown);
    return () => document.removeEventListener('keydown', onKeyDown);
  }, [canEdit, catalog, selectedPart]);

  const sendStateAction = (action: string, extra: Record<string, string | number> = {}) => {
    if (!canEdit) return;
    act(action, {
      kind: str(catalog?.kind),
      name: str(draft.name),
      code: str(draft.code),
      state: JSON.stringify(draft),
      ...extra,
    });
  };

  const handleSave = () => {
    if (!canEdit) return;
    sendStateAction('save');
    setSavedSig(serializeDraftSignature(draft));
    setLocalStatus('Save requested.');
  };

  const handlePreview = () => {
    if (!canEdit) return;
    sendStateAction('preview');
    setLocalStatus('Checking design...');
  };

  const handleImportCode = (code: string) => {
    if (!canEdit) return;
    act('import_code', { kind: str(catalog?.kind), code });
    setLocalStatus('Importing design code...');
  };

  const handleExportCode = () => {
    if (interactive) {
      act('export_code', { kind: str(catalog?.kind), code: str(draft.code) });
    }
  };

  const handleSelectPreset = (preset: PlannerPreset) => {
    if (!canEdit) return;
    if (preset.state) {
      commitDraft({
        ...draft,
        ...preset.state,
        name: str(preset.state.name || preset.name || draft.name),
        code: str(preset.code ?? preset.state.code ?? draft.code),
      });
    }
    act('load_preset', {
      kind: str(catalog?.kind),
      preset: str(preset.id ?? preset.name),
      ...(preset.code ? { code: str(preset.code) } : {}),
    });
    setLocalStatus(`Loaded preset: ${str(preset.name || preset.id)}.`);
  };

  const handleToggleLayer = (id: PlannerLayerId) => {
    setLayers(prev => ({ ...prev, [id]: !prev[id] }));
  };

  const handleDomainAction = (action: PlannerDomainAction) => {
    if (!canEdit) return;
    const id = str(action.id);
    if (!id) return;
    sendStateAction('domain_action', { domain_action: id });
  };

  const handleFocusCheck = (finding: PlannerCheckFinding, index: number) => {
    setActiveCheckIndex(index);
    const cells = list(finding.cells).map(str).filter(Boolean);
    setHighlightedCells(new Set(cells));

    if (finding.part) {
      const partKey = str(finding.part);
      if (list(catalog?.parts).some(p => str(p.key) === partKey)) {
        setSelectedPart(partKey);
      }
    }

    if (finding.deck !== undefined && finding.deck !== null && finding.deck !== '') {
      const targetDeck = Number(finding.deck);
      if (Number.isFinite(targetDeck)) {
        setHistory(prev => ({
          ...prev,
          present: { ...prev.present, active_deck: targetDeck },
        }));
      }
    }

    // For train consist findings whose cells are 1-based car numbers, select the first named car.
    if (viewportKind === 'consist' && cells.length > 0 && draft.consist?.cars?.length) {
      const carIndex = Number(cells[0]) - 1;
      if (Number.isInteger(carIndex) && carIndex >= 0 && carIndex < draft.consist.cars.length) {
        setHistory(prev => ({
          ...prev,
          present: {
            ...prev.present,
            consist: { ...prev.present.consist, selected_car: carIndex },
          },
        }));
      }
    }
  };

  const handleClearCheckFocus = () => {
    setActiveCheckIndex(null);
    setHighlightedCells(new Set());
  };

  const handleChangeDeck = (deck: number) => {
    setHistory(prev => ({
      ...prev,
      present: { ...prev.present, active_deck: deck },
    }));
  };

  const handleToggleLoft = (deck: number) => {
    const existing = list(draft.lofts).map(Number);
    const nextLofts = existing.includes(deck) ? existing.filter(n => n !== deck) : [...existing, deck].sort((a, b) => a - b);
    patchDraft({ lofts: nextLofts });
  };

  const handleForecast = (triggerId: string, back: boolean) => {
    if (!canEdit) return;
    sendStateAction('forecast', { trigger: triggerId, back: back ? 1 : 0 });
  };

  const renderViewport = () => {
    switch (viewportKind) {
      case 'consist':
        return (
          <ConsistGridViewport
            catalog={catalog}
            consist={draft.consist}
            selectedPart={selectedPart}
            direction={direction}
            selectedSkin={str(draft.skin)}
            layers={layers}
            highlightedCells={highlightedCells}
            interactive={canEdit}
            onChangeConsist={consist => patchDraft({ consist })}
          />
        );
      case 'stack':
        return (
          <StackSvgViewport
            catalog={catalog}
            stack={draft.stack}
            selectedPart={selectedPart}
            highlightedCells={highlightedCells}
            interactive={canEdit}
            onChangeStack={stack => patchDraft({ stack })}
          />
        );
      case 'graph':
        return (
          <NodeGraphViewport
            catalog={catalog}
            graph={draft.graph}
            selectedPart={selectedPart}
            highlightedCells={highlightedCells}
            interactive={canEdit}
            onChangeGraph={graph => patchDraft({ graph })}
            onForecast={handleForecast}
          />
        );
      case 'route':
        return (
          <RouteSiteViewport
            catalog={catalog}
            route={draft.route}
            selectedPart={selectedPart}
            highlightedCells={highlightedCells}
            interactive={canEdit}
            onChangeRoute={route => patchDraft({ route })}
          />
        );
      case 'slots':
        return (
          <SlotTreeViewport
            catalog={catalog}
            slots={draft.slots}
            highlightedCells={highlightedCells}
            interactive={canEdit}
            onChangeSlots={slots => patchDraft({ slots })}
          />
        );
      case 'grid':
      default:
        return (
          <GridCanvasViewport
            catalog={catalog}
            grid={draft.grid}
            activeDeck={Number(draft.active_deck ?? 0)}
            lofts={draft.lofts}
            selectedPart={selectedPart}
            direction={direction}
            selectedSkin={str(draft.skin)}
            layers={layers}
            highlightedCells={highlightedCells}
            interactive={canEdit}
            onChangeGrid={grid => patchDraft({ grid })}
            onChangeDeck={handleChangeDeck}
            onToggleLoft={handleToggleLoft}
          />
        );
    }
  };

  return (
    <PlannerShell
      catalog={catalog}
      name={str(draft.name)}
      code={str(draft.code)}
      dirty={dirty}
      interactive={canEdit}
      canUndo={canUndo(history)}
      canRedo={canRedo(history)}
      layers={layers}
      statusText={localStatus || str(data.status_text)}
      readOnlyReason={readOnlyReason}
      onNameChange={name => patchDraft({ name })}
      onSelectPreset={handleSelectPreset}
      onUndo={() => setHistory(prev => undoHistory(prev))}
      onRedo={() => setHistory(prev => redoHistory(prev))}
      onSave={handleSave}
      onPreview={handlePreview}
      onImportCode={handleImportCode}
      onExportCode={handleExportCode}
      onToggleLayer={handleToggleLayer}
      onDomainAction={handleDomainAction}
      palette={
        <PalettePanel
          catalog={catalog}
          selectedPart={selectedPart}
          hoveredPart={hoveredPart}
          direction={direction}
          selectedSkin={str(draft.skin)}
          interactive={canEdit}
          onSelectPart={setSelectedPart}
          onHoverPart={setHoveredPart}
          onRotate={() => setDirection(d => nextDir(d))}
          onSelectSkin={skin => patchDraft({ skin })}
        />
      }
      viewport={renderViewport()}
      inspector={
        <InspectorPanel
          figures={data.figures}
          checks={data.checks}
          activeCheckIndex={activeCheckIndex}
          onFocusCheck={handleFocusCheck}
          onClearCheckFocus={handleClearCheckFocus}
        />
      }
    />
  );
}
