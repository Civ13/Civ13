import { Button } from 'tgui-core/components';
import type { ToolWorkbenchData } from '../data';
import type { ScreenProps } from '../types';
import { list, str } from './common';
import { Pill } from './kit';

// Consolidated 4-domain tool workbench (toolmaker, woodworker, armourer, machine_shop).
export function ToolWorkbench(ui: ScreenProps<ToolWorkbenchData>) {
  const { data, act, interactive } = ui;
  const readonly = !interactive;
  const domain = str(data.domain).trim() || 'toolmaker';
  const busy = !!data.busy;
  const tray = list(data.tray);
  const recipes = list(data.recipes);
  const selected = str(data.selected).trim();

  return (
    <div className="winsp-root" role="region" aria-label={str(data.name) || 'Tool Workbench'}>
      <header className="winsp-bar">
        <h1>{str(data.name) || 'Tool Workbench'}</h1>
        <Pill tone="info">{domain}</Pill>
        {busy ? <Pill tone="progress">Work in progress</Pill> : null}
      </header>

      <section aria-label="On Bench Tray">
        <h2>On Bench Tray</h2>
        {tray.length ? (
          <ul>
            {tray.map((item, i) => (
              <li key={str(item.ref) || i}>
                <span>{str(item.name)}</span>
                {readonly ? null : (
                  <Button
                    disabled={busy}
                    onClick={() => act('retrieve_item', { ref: str(item.ref) })}
                  >
                    Retrieve
                  </Button>
                )}
              </li>
            ))}
          </ul>
        ) : (
          <p>The bench tray is empty.</p>
        )}
      </section>

      <section aria-label="Recipes">
        <h2>Recipes</h2>
        {recipes.length ? (
          <ul>
            {recipes.map((recipe, i) => {
              const id = str(recipe.id);
              const active = id === selected;
              return (
                <li key={id || i}>
                  <span>{str(recipe.name)}</span>
                  {recipe.requirements ? <small> {str(recipe.requirements)}</small> : null}
                  {readonly ? null : (
                    <Button
                      selected={active}
                      disabled={busy}
                      onClick={() => act('select_recipe', { id })}
                    >
                      {active ? 'Selected' : 'Select'}
                    </Button>
                  )}
                </li>
              );
            })}
          </ul>
        ) : (
          <p>No recipes available here.</p>
        )}
      </section>

      {readonly ? null : (
        <footer>
          <Button
            disabled={busy || !selected}
            onClick={() => act('assemble', { id: selected })}
          >
            Assemble
          </Button>
          <Button
            disabled={busy || !tray.length}
            onClick={() => act('retrieve_all')}
          >
            Retrieve All
          </Button>
        </footer>
      )}
    </div>
  );
}
