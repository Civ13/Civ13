import { useState, type MouseEvent } from 'react';
import { Button, NoticeBox } from 'tgui-core/components';
import { list, str } from '../../common';
import { Pill } from '../../kit';
import type {
  DesignPlannerCatalog,
  GraphBusType,
  GraphData,
  GraphNodeState,
} from '../types';

export type NodeGraphViewportProps = {
  catalog?: DesignPlannerCatalog;
  graph?: GraphData;
  selectedPart: string;
  highlightedCells: Set<string>;
  interactive: boolean;
  onChangeGraph: (next: GraphData) => void;
  onForecast?: (triggerId: string, back: boolean) => void;
};

const DEFAULT_BUS_TYPES: GraphBusType[] = [
  { id: 'signal', label: 'Signal / Cord', color: '#ffd985', dash: '' },
  { id: 'power', label: 'Power', color: '#6fb3e0', dash: '6 3' },
  { id: 'fuel', label: 'Fuel', color: '#e08b4f', dash: '4 2' },
  { id: 'torque', label: 'Torque', color: '#c4e8c0', dash: '8 2 2 2' },
  { id: 'fluid', label: 'Fluid', color: '#7ad1c4', dash: '2 3' },
  { id: 'load', label: 'Load', color: '#d4a5e8', dash: '5 5' },
];

const GRAPH_W = 460;
const GRAPH_H = 340;
const NODE_W = 108;
const NODE_H = 44;

export function NodeGraphViewport(props: NodeGraphViewportProps) {
  const { catalog, graph, selectedPart, highlightedCells, interactive, onChangeGraph, onForecast } = props;

  const cfg = catalog?.graph;
  const nodes = list(graph?.nodes);
  const edges = list(graph?.edges);
  const busTypes = list(cfg?.bus_types).length ? list(cfg?.bus_types) : DEFAULT_BUS_TYPES;
  const activeBus = str(graph?.active_bus || busTypes[0]?.id || 'signal');
  const maxNodes = Number(cfg?.max_nodes ?? 24);
  const maxEdges = Number(cfg?.max_edges ?? 32);
  const canForecast = cfg?.can_forecast !== 0 && cfg?.mode !== 'bus';

  const [wireSource, setWireSource] = useState<string>('');
  const [draggingId, setDraggingId] = useState<string>('');
  const [dragPos, setDragPos] = useState<{ x: number; y: number } | null>(null);
  const [selectedNodeId, setSelectedNodeId] = useState<string>('');
  const [busFilter, setBusFilter] = useState<string>('all');

  const safeBusColor = (raw: unknown): string =>
    typeof raw === 'string' && /^#[0-9a-f]{3,8}$/i.test(raw) ? raw : '#ffd985';

  const nodeCoords = (node: GraphNodeState): { x: number; y: number } => {
    if (draggingId && dragPos && str(node.id) === draggingId) return dragPos;
    return { x: Number(node.x ?? 20), y: Number(node.y ?? 20) };
  };

  const parts = list(catalog?.parts);
  const partMap = new Map(parts.map(p => [str(p.key), p]));
  const busMap = new Map(busTypes.map(b => [str(b.id), b]));

  const update = (next: Partial<GraphData>) => {
    onChangeGraph({
      nodes,
      edges,
      active_bus: activeBus,
      forecast: graph?.forecast ?? null,
      ...next,
    });
  };

  const addNode = () => {
    if (!interactive || !selectedPart || selectedPart === 'x' || nodes.length >= maxNodes) return;
    const part = partMap.get(selectedPart);
    const col = nodes.length % 3;
    const row = Math.floor(nodes.length / 3);
    const newNode: GraphNodeState = {
      id: `n-${nodes.length + 1}-${Date.now()}`,
      key: selectedPart,
      label: str(part?.name) || selectedPart,
      role: str(part?.role) || 'node',
      x: 30 + col * 140,
      y: 26 + row * 72,
    };
    update({ nodes: [...nodes, newNode] });
    setSelectedNodeId(str(newNode.id));
  };

  const removeNode = (id: string) => {
    if (!interactive) return;
    update({
      nodes: nodes.filter(n => str(n.id) !== id),
      edges: edges.filter(e => str(e.from) !== id && str(e.to) !== id),
    });
    if (selectedNodeId === id) setSelectedNodeId('');
    if (wireSource === id) setWireSource('');
  };

  const connectNodes = (fromId: string, toId: string) => {
    if (!interactive || !fromId || !toId || fromId === toId || edges.length >= maxEdges) return;
    const dup = edges.some(e => str(e.from) === fromId && str(e.to) === toId && str(e.bus || activeBus) === activeBus);
    if (dup) return;
    update({
      edges: [
        ...edges,
        {
          id: `e-${fromId}-${toId}-${activeBus}`,
          from: fromId,
          to: toId,
          bus: activeBus,
        },
      ],
    });
  };

  const removeEdge = (edgeId: string) => {
    if (!interactive) return;
    update({ edges: edges.filter(e => str(e.id) !== edgeId) });
  };

  const handleNodeClick = (node: GraphNodeState) => {
    const id = str(node.id);
    setSelectedNodeId(id);
    if (!interactive) return;
    if (wireSource && wireSource !== id) {
      connectNodes(wireSource, id);
      setWireSource('');
    }
  };

  const handleSvgMouseMove = (event: MouseEvent<SVGSVGElement>) => {
    if (!draggingId || !interactive) return;
    const rect = event.currentTarget.getBoundingClientRect();
    const nx = Math.max(8, Math.min(GRAPH_W - NODE_W - 8, Math.round(event.clientX - rect.left - NODE_W / 2)));
    const ny = Math.max(8, Math.min(GRAPH_H - NODE_H - 8, Math.round(event.clientY - rect.top - NODE_H / 2)));
    setDragPos({ x: nx, y: ny });
  };

  const commitDrag = () => {
    if (draggingId && dragPos && interactive) {
      update({
        nodes: nodes.map(n => (str(n.id) === draggingId ? { ...n, x: dragPos.x, y: dragPos.y } : n)),
      });
    }
    setDraggingId('');
    setDragPos(null);
  };

  const visibleEdges = busFilter === 'all' ? edges : edges.filter(e => str(e.bus || 'signal') === busFilter);
  const selectedNode = nodes.find(n => str(n.id) === selectedNodeId);
  const triggers = nodes.filter(n => str(n.role) === 'trigger');

  return (
    <div className="dp-graph-vp" data-viewport="graph">
      <div className="dp-vp-toolbar" role="toolbar" aria-label="Node graph controls">
        <div className="dp-btn-group">
          <Button disabled={!interactive || !selectedPart || selectedPart === 'x' || nodes.length >= maxNodes} onClick={addNode}>
            Add node
          </Button>
          {selectedNode ? (
            <>
              <Button
                selected={wireSource === str(selectedNode.id)}
                disabled={!interactive}
                onClick={() => setWireSource(prev => (prev === str(selectedNode.id) ? '' : str(selectedNode.id)))}
              >
                {wireSource === str(selectedNode.id) ? 'Pick target...' : 'Wire from selected'}
              </Button>
              <Button disabled={!interactive} onClick={() => removeNode(str(selectedNode.id))}>
                Remove node
              </Button>
            </>
          ) : null}
        </div>

        <label className="dp-inline-field">
          <span>Bus</span>
          <select
            aria-label="Active wire or bus type"
            disabled={!interactive}
            value={activeBus}
            onChange={event => update({ active_bus: event.target.value })}
          >
            {busTypes.map(bus => (
              <option key={str(bus.id)} value={str(bus.id)}>
                {str(bus.label) || str(bus.id)}
              </option>
            ))}
          </select>
        </label>

        {busTypes.length > 1 && (
          <label className="dp-inline-field">
            <span>Show</span>
            <select aria-label="Filter visible buses" value={busFilter} onChange={event => setBusFilter(event.target.value)}>
              <option value="all">All buses</option>
              {busTypes.map(bus => (
                <option key={str(bus.id)} value={str(bus.id)}>
                  {str(bus.label) || str(bus.id)}
                </option>
              ))}
            </select>
          </label>
        )}
      </div>

      {wireSource ? (
        <p className="dp-hint" role="status">
          Wiring from {str(nodes.find(n => str(n.id) === wireSource)?.label) || wireSource}: click a target node to connect.
        </p>
      ) : null}

      <div className="dp-graph-canvas-wrap">
        <svg
          className="dp-graph-svg"
          width={GRAPH_W}
          height={GRAPH_H}
          viewBox={`0 0 ${GRAPH_W} ${GRAPH_H}`}
          role="img"
          aria-label={`Node graph with ${nodes.length} nodes and ${edges.length} connections`}
          onMouseMove={handleSvgMouseMove}
          onMouseUp={commitDrag}
          onMouseLeave={commitDrag}
        >
          <rect x={0} y={0} width={GRAPH_W} height={GRAPH_H} fill="#1b1712" stroke="#54432f" />

          {/* Edges */}
          {visibleEdges.map(edge => {
            const fromNode = nodes.find(n => str(n.id) === str(edge.from));
            const toNode = nodes.find(n => str(n.id) === str(edge.to));
            if (!fromNode || !toNode) return null;
            const fromPos = nodeCoords(fromNode);
            const toPos = nodeCoords(toNode);
            const x1 = fromPos.x + NODE_W;
            const y1 = fromPos.y + NODE_H / 2;
            const x2 = toPos.x;
            const y2 = toPos.y + NODE_H / 2;
            const busInfo = busMap.get(str(edge.bus || 'signal'));
            const stroke = safeBusColor(busInfo?.color);
            const midX = (x1 + x2) / 2;
            return (
              <g key={str(edge.id)} className="dp-graph-edge">
                <path
                  d={`M ${x1} ${y1} C ${midX} ${y1}, ${midX} ${y2}, ${x2} ${y2}`}
                  fill="none"
                  stroke={stroke}
                  strokeWidth={2}
                  strokeDasharray={busInfo?.dash || undefined}
                />
                <circle cx={x2} cy={y2} r={3.5} fill={stroke} />
              </g>
            );
          })}

          {/* Nodes */}
          {nodes.map(node => {
            const id = str(node.id);
            const { x: nx, y: ny } = nodeCoords(node);
            const isSelected = id === selectedNodeId;
            const isWireSrc = id === wireSource;
            const isLit = highlightedCells.has(id);
            const stroke = isLit ? '#ef8a80' : isWireSrc ? '#9ed2ff' : isSelected ? '#ffd985' : '#806040';
            return (
              <g
                key={id}
                data-node-id={id}
                transform={`translate(${nx}, ${ny})`}
                style={{ cursor: interactive ? 'grab' : 'default' }}
                onMouseDown={() => {
                  if (interactive && !wireSource) {
                    setDraggingId(id);
                    setDragPos({ x: Number(node.x ?? 20), y: Number(node.y ?? 20) });
                  }
                }}
                onClick={() => handleNodeClick(node)}
              >
                <rect width={NODE_W} height={NODE_H} rx={5} fill="#30271e" stroke={stroke} strokeWidth={isSelected || isLit ? 2.5 : 1.5} />
                <text x={8} y={17} fontSize={11} fontWeight="bold" fill="#eee5d3">
                  {str(node.label || node.key).slice(0, 15)}
                </text>
                <text x={8} y={33} fontSize={9.5} fill="#bfae96">
                  {str(node.role || 'part')} ({str(node.key)})
                </text>
              </g>
            );
          })}
        </svg>
      </div>

      <div className="dp-graph-lists">
        <div className="dp-graph-panel">
          <h3>Nodes ({nodes.length})</h3>
          {nodes.length === 0 ? (
            <NoticeBox>No nodes placed. Choose a part and press Add node.</NoticeBox>
          ) : (
            <ul className="dp-graph-node-list" aria-label="Graph nodes">
              {nodes.map(node => {
                const id = str(node.id);
                return (
                  <li key={id} className={highlightedCells.has(id) ? 'dp-node-lit' : undefined}>
                    <button
                      type="button"
                      className={`dp-node-pick${selectedNodeId === id ? ' dp-node-pick-on' : ''}`}
                      onClick={() => handleNodeClick(node)}
                    >
                      <strong>{str(node.label || node.key)}</strong>
                      <small>{str(node.role)}</small>
                    </button>
                  </li>
                );
              })}
            </ul>
          )}
        </div>

        <div className="dp-graph-panel">
          <h3>Connections ({visibleEdges.length})</h3>
          {visibleEdges.length === 0 ? (
            <p className="dp-hint">Select a node, press Wire from selected, then click a target node.</p>
          ) : (
            <ul className="dp-graph-edge-list" aria-label="Graph connections">
              {visibleEdges.map(edge => {
                const fromLabel = str(nodes.find(n => str(n.id) === str(edge.from))?.label ?? edge.from);
                const toLabel = str(nodes.find(n => str(n.id) === str(edge.to))?.label ?? edge.to);
                const busLabel = str(busMap.get(str(edge.bus || 'signal'))?.label ?? edge.bus ?? 'signal');
                return (
                  <li key={str(edge.id)}>
                    <span>
                      {fromLabel} -&gt; {toLabel} <Pill tone="info">{busLabel}</Pill>
                    </span>
                    <Button disabled={!interactive} onClick={() => removeEdge(str(edge.id))}>
                      Unwire
                    </Button>
                  </li>
                );
              })}
            </ul>
          )}
        </div>
      </div>

      {canForecast && triggers.length > 0 && (
        <div className="dp-forecast-bar" role="region" aria-label="Trigger forecast">
          <h3>Forecast triggers</h3>
          <div className="dp-btn-group">
            {triggers.map(trigger => {
              const id = str(trigger.id);
              const label = str(trigger.label || trigger.key);
              const isLever = str(trigger.key) === 'L';
              return (
                <span key={id} className="dp-forecast-item">
                  <Button disabled={!interactive} onClick={() => onForecast?.(id, false)}>
                    Forecast {label}
                  </Button>
                  {isLever ? (
                    <Button disabled={!interactive} onClick={() => onForecast?.(id, true)}>
                      Throw back
                    </Button>
                  ) : null}
                </span>
              );
            })}
          </div>
          {graph?.forecast && list(graph.forecast.lines).length > 0 ? (
            <ul className="dp-forecast-lines" role="status">
              {list(graph.forecast.lines).map((line, i) => (
                <li key={i}>{str(line)}</li>
              ))}
            </ul>
          ) : null}
        </div>
      )}
    </div>
  );
}
