"""The coordinator's durable limit for delegated inactive work."""
import time


# An individual grant period covers at most two minutes of game work.
ASSIGNMENT_SECONDS = 125
# The game consumes an award proof within five seconds of starting its lookup.
# Keep the account fenced during that window, even after early release.
AWARD_SECONDS = 6
RETIRED_SECONDS = 30  # longer than an agent's pending request lifetime
ACQUIRE = ('acquire', 'acquire_work')
OPERATIONS = (*ACQUIRE, 'check', 'award', 'renew', 'release')


def init_inactive_assignments(db):
    db.execute('''CREATE TABLE IF NOT EXISTS inactive_assignment(
        grant TEXT PRIMARY KEY, account TEXT NOT NULL, owner TEXT NOT NULL, region TEXT NOT NULL,
        expires REAL NOT NULL, award_until REAL NOT NULL DEFAULT 0, retired INTEGER NOT NULL DEFAULT 0,
        renewable INTEGER NOT NULL DEFAULT 0)''')
    if 'renewable' not in {column[1] for column in db.execute('PRAGMA table_info(inactive_assignment)')}:
        db.execute('ALTER TABLE inactive_assignment ADD COLUMN renewable INTEGER NOT NULL DEFAULT 0')
    db.execute('CREATE INDEX IF NOT EXISTS inactive_assignment_account ON inactive_assignment(account)')


def apply_inactive_assignment(db, origin, owner, grant, operation, clock=time.time):
    """Update one grant under the coordinator's existing write transaction."""
    now = clock()
    account = owner[2:] if owner.startswith('@') else owner
    db.execute('DELETE FROM inactive_assignment WHERE expires < ?', (now - RETIRED_SECONDS,))
    old = db.execute('SELECT owner, region, expires, retired, renewable FROM inactive_assignment WHERE grant = ?', (grant,)).fetchone()
    ours = old is not None and old[:2] == (owner, origin)
    if operation == 'release':
        if ours and not old[3] and old[2] > now:
            db.execute('UPDATE inactive_assignment SET retired = 1 WHERE grant = ?', (grant,))
            return 'RELEASED'
        elif old is None:
            # A release can overtake its acquisition after a lost reply.
            db.execute('INSERT INTO inactive_assignment(grant, account, owner, region, expires, retired) '
                       'VALUES (?, ?, ?, ?, ?, 1)', (grant, account, owner, origin, now))
        return 'STALE'
    live = ours and not old[3] and old[2] > now
    if operation in ACQUIRE and old is None:
        if db.execute('SELECT 1 FROM inactive_assignment WHERE account = ? AND '
                      '((retired = 0 AND expires > ?) OR award_until > ?) LIMIT 1', (account, now, now)).fetchone():
            return 'BUSY'
        db.execute('INSERT INTO inactive_assignment(grant, account, owner, region, expires, renewable) VALUES (?, ?, ?, ?, ?, ?)',
                   (grant, account, owner, origin, now + ASSIGNMENT_SECONDS, int(operation == 'acquire_work')))
        return 'LOCAL'
    if not live:
        return 'STALE'
    if operation == 'renew':
        if not old[4]:
            return 'STALE'
        db.execute('UPDATE inactive_assignment SET expires = ? WHERE grant = ?', (now + ASSIGNMENT_SECONDS, grant))
    elif operation in ACQUIRE and old[4] != int(operation == 'acquire_work'):
        return 'STALE'
    elif operation == 'award':
        if old[2] <= now + AWARD_SECONDS:
            return 'STALE'
        db.execute('UPDATE inactive_assignment SET award_until = ? WHERE grant = ?', (now + AWARD_SECONDS, grant))
    return 'LOCAL'
