import React from 'react';

export type GraphPortWireProps = {
  fromLabel: string;
  toLabel: string;
  active?: boolean;
  color?: string;
};

/** Shared lightweight SVG port-and-wire connector usable across Wiremod and Spellwork composers. */
export function GraphPortWire({ fromLabel, toLabel, active = true, color = '#b47b39' }: GraphPortWireProps) {
  return (
    <svg
      width="48"
      height="24"
      viewBox="0 0 48 24"
      aria-label={`${fromLabel} to ${toLabel}`}
      role="img"
      style={{ verticalAlign: 'middle' }}>
      <circle cx="6" cy="12" r="4" fill={active ? color : '#777'} />
      <path
        d="M10 12 C22 12, 26 12, 38 12"
        stroke={active ? color : '#777'}
        strokeWidth="2.5"
        fill="none"
      />
      <circle cx="42" cy="12" r="4" fill={active ? color : '#777'} />
    </svg>
  );
}
