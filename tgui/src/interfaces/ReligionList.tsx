import type { ReligionListData } from '../data';
import type { ScreenProps } from '../types';
import { SnapshotTable, cell } from './kit';

const GRADE_NAMES = ['Shrine', 'Chapel', 'Church', 'Great church', 'Cathedral'];
const gradeCell = (row: NonNullable<ReligionListData['religions']>[number]) =>
  typeof row.grade === 'number' && row.grade >= 0 && row.grade < GRADE_NAMES.length
    ? GRADE_NAMES[row.grade]
    : '-';

export function ReligionList({ data }: ScreenProps<ReligionListData>) {
  return <SnapshotTable label="Religion list" rows={data.religions} empty="No religions have been founded."
    hint="Snapshot of founded religions, largest first. Use Check Religion List again to refresh."
    columns={[{ label: 'Religion', cell: cell('name') }, { label: 'Tradition', cell: cell('tradition') },
      { label: 'Sanctuary', cell: gradeCell },
      { label: 'Members', align: 'right', cell: cell('members') }]} />;
}
