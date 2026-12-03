import type { Data } from '../types';
import { str } from './common';

export function AtlasReferenceText({ text, reference, interactive, follow }: {
  text: unknown;
  reference?: Data | null;
  interactive: boolean;
  follow: (id: string) => void;
}) {
  const plain = str(text);
  if (!reference || typeof reference.id !== 'string' || !reference.id) return plain;
  const { id } = reference;
  const before = str(reference.before), label = str(reference.label), after = str(reference.after);
  if (!label || before + label + after !== plain) return plain;
  return <>{before}<button type="button" className="craft-link" disabled={!interactive}
    onClick={() => follow(id)}>{label}</button>{after}</>;
}
