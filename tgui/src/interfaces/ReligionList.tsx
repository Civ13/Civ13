import type { ReligionListData } from '../data';
import type { ScreenProps } from '../types';
import { SnapshotTable, cell } from './kit';

export function ReligionList({ data }: ScreenProps<ReligionListData>) {
  return <SnapshotTable label="Religion list" rows={data.religions} empty="No religions have been founded."
    hint="Snapshot of founded religions, largest first. Use Check Religion List again to refresh."
    columns={[{ label: 'Religion', cell: cell('name') }, { label: 'Tradition', cell: cell('tradition') },
      { label: 'Members', align: 'right', cell: cell('members') }]} />;
}
