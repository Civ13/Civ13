import { Button, NoticeBox } from 'tgui-core/components';
import { list, str } from '../../common';
import { Pill } from '../../kit';
import type {
  DesignPlannerCatalog,
  PalettePart,
  SlotInstalledPart,
  SlotNodeState,
  SlotsData,
} from '../types';

export type SlotTreeViewportProps = {
  catalog?: DesignPlannerCatalog;
  slots?: SlotsData;
  highlightedCells: Set<string>;
  interactive: boolean;
  onChangeSlots: (next: SlotsData) => void;
};

function updateSlotTree(nodes: SlotNodeState[], targetId: string, installed: SlotInstalledPart | null): SlotNodeState[] {
  return nodes.map(node => {
    if (str(node.id) === targetId) {
      return { ...node, installed };
    }
    if (node.children && node.children.length > 0) {
      return { ...node, children: updateSlotTree(node.children, targetId, installed) };
    }
    return node;
  });
}

function collectCapabilities(nodes: SlotNodeState[]): string[] {
  const out = new Set<string>();
  const visit = (items: SlotNodeState[]) => {
    for (const node of items) {
      for (const cap of list(node.installed?.capabilities)) {
        const text = str(cap);
        if (text) out.add(text);
      }
      if (node.children) visit(node.children);
    }
  };
  visit(nodes);
  return [...out];
}

function collectFaults(nodes: SlotNodeState[], baseFaults: string[]): string[] {
  const out = [...baseFaults];
  const visit = (items: SlotNodeState[]) => {
    for (const node of items) {
      if (node.required && !node.installed) {
        out.push(`Missing required ${str(node.label || node.id)}.`);
      }
      if (node.installed?.fault) {
        out.push(`${str(node.label || node.id)}: ${str(node.installed.fault)}`);
      }
      if (node.children) visit(node.children);
    }
  };
  visit(nodes);
  return [...new Set(out)];
}

export function SlotTreeViewport(props: SlotTreeViewportProps) {
  const { catalog, slots, highlightedCells, interactive, onChangeSlots } = props;

  const nodes = list(slots?.nodes);
  const parts = list(catalog?.parts);
  const rootLabel = str(slots?.root_name || catalog?.slots?.root_label || catalog?.title || 'Assembly');

  const combinedCapabilities = [
    ...new Set([...list(slots?.capabilities).map(str).filter(Boolean), ...collectCapabilities(nodes)]),
  ];
  const combinedFaults = collectFaults(nodes, list(slots?.faults).map(str).filter(Boolean));

  const eligibleParts = (node: SlotNodeState): PalettePart[] => {
    const allowed = list(node.allowed_keys).map(str).filter(Boolean);
    if (allowed.length > 0) {
      const set = new Set(allowed);
      return parts.filter(p => set.has(str(p.key)));
    }
    const slotType = str(node.slot_type || node.id);
    return parts.filter(p => str(p.slot) === slotType);
  };

  const installInSlot = (slotId: string, partKey: string) => {
    if (!interactive) return;
    if (!partKey) {
      onChangeSlots({
        ...slots,
        nodes: updateSlotTree(nodes, slotId, null),
      });
      return;
    }
    const chosen = parts.find(p => str(p.key) === partKey);
    const installed: SlotInstalledPart = {
      key: partKey,
      name: str(chosen?.name || partKey),
      capabilities: list(chosen?.capabilities).map(str),
      condition: 100,
    };
    onChangeSlots({
      ...slots,
      nodes: updateSlotTree(nodes, slotId, installed),
    });
  };

  const renderNode = (node: SlotNodeState, depth: number) => {
    const id = str(node.id);
    const installed = node.installed && typeof node.installed === 'object' ? node.installed : null;
    const options = eligibleParts(node);
    const lit = highlightedCells.has(id);
    const missingRequired = !!node.required && !installed;
    const hasFault = !!installed?.fault || missingRequired;

    return (
      <li
        key={id}
        className={`dp-slot-node${lit ? ' dp-slot-node-lit' : ''}${hasFault ? ' dp-slot-node-fault' : ''}`}
        style={{ marginLeft: depth * 16 }}
      >
        <div className="dp-slot-card" role="group" aria-label={`${str(node.label || id)} slot`}>
          <div className="dp-slot-head">
            <strong>{str(node.label || id)}</strong>
            <span className="dp-slot-badges">
              {node.slot_type ? <Pill tone="plain">{str(node.slot_type)}</Pill> : null}
              {node.required ? (
                <Pill tone={installed ? 'good' : 'warn'}>{installed ? 'Fitted' : 'Required'}</Pill>
              ) : (
                <Pill tone={installed ? 'info' : 'muted'}>{installed ? 'Fitted' : 'Optional'}</Pill>
              )}
            </span>
          </div>

          <div className="dp-slot-body">
            {installed ? (
              <div className="dp-slot-installed">
                <span className="dp-slot-part-name">{str(installed.name || installed.key)}</span>
                {installed.detail ? <small className="dp-slot-detail">{str(installed.detail)}</small> : null}
                {installed.condition !== undefined ? (
                  <small className="dp-slot-detail">{Math.round(Number(installed.condition))}% condition</small>
                ) : null}
                {list(installed.capabilities).length > 0 ? (
                  <span className="dp-slot-caps">
                    {list(installed.capabilities).map((cap, i) => (
                      <Pill key={i} tone="good">
                        {str(cap)}
                      </Pill>
                    ))}
                  </span>
                ) : null}
                {installed.fault ? <p className="dp-slot-fault-text">Fault: {str(installed.fault)}</p> : null}
              </div>
            ) : (
              <p className="dp-hint">Empty slot.</p>
            )}

            <div className="dp-slot-controls">
              {options.length > 0 && (
                <label className="dp-inline-field">
                  <span className="rs-sr">Choose part for {str(node.label || id)}</span>
                  <select
                    aria-label={`Select part for ${str(node.label || id)}`}
                    disabled={!interactive}
                    value={str(installed?.key ?? '')}
                    onChange={event => installInSlot(id, event.target.value)}
                  >
                    <option value="">-- Empty --</option>
                    {options.map(opt => (
                      <option key={str(opt.key)} value={str(opt.key)}>
                        {str(opt.name || opt.key)}
                      </option>
                    ))}
                  </select>
                </label>
              )}
              {installed && (
                <Button disabled={!interactive} onClick={() => installInSlot(id, '')}>
                  Remove
                </Button>
              )}
            </div>
          </div>
        </div>

        {node.children && node.children.length > 0 ? (
          <ul className="dp-slot-children" role="list">
            {node.children.map(child => renderNode(child, depth + 1))}
          </ul>
        ) : null}
      </li>
    );
  };

  return (
    <div className="dp-slots-vp" data-viewport="slots">
      <div className="dp-slots-summary">
        <h3>{rootLabel}</h3>
        <div className="dp-slots-caps-bar" aria-label="Assembly capabilities">
          <span>Capabilities:</span>
          {combinedCapabilities.length > 0 ? (
            combinedCapabilities.map(cap => (
              <Pill key={cap} tone="good">
                {cap}
              </Pill>
            ))
          ) : (
            <Pill tone="muted">None</Pill>
          )}
        </div>
        {combinedFaults.length > 0 ? (
          <div className="dp-slots-faults" role="alert">
            <strong>Faults:</strong>
            <ul>
              {combinedFaults.map((fault, i) => (
                <li key={i}>{fault}</li>
              ))}
            </ul>
          </div>
        ) : (
          <p className="dp-slots-ok">
            <Pill tone="good">No slot faults</Pill>
          </p>
        )}
      </div>

      {nodes.length > 0 ? (
        <ul className="dp-slot-tree" role="list" aria-label="Component slots">
          {nodes.map(node => renderNode(node, 0))}
        </ul>
      ) : (
        <NoticeBox>No component slots defined for this assembly.</NoticeBox>
      )}
    </div>
  );
}
