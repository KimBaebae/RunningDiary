#!/usr/bin/env python3
"""Local CI watch ledger; stdin JSON commands, no network or scheduler mutation."""
import argparse
import datetime as dt
import fcntl
import json
import os
from pathlib import Path
import tempfile

TERMINAL = {'success', 'closed', 'cancelled', 'superseded', 'blocked'}

def stamp(value):
    return dt.datetime.fromisoformat(value.replace('Z', '+00:00'))

def apply(state, cmd, now):
    targets = state.setdefault('targets', [])
    op = cmd['op']
    target = next((t for t in targets if t['key'] == cmd.get('key')), None)
    if op == 'arm':
        if not cmd.get('evidence') or not cmd.get('expected') or not cmd.get('sha'):
            raise ValueError('arm requires actual event evidence, SHA and expected workflow IDs')
        if len(set(cmd['expected'])) != len(cmd['expected']):
            raise ValueError('duplicate expected workflow')
        if target and target['status'] == 'watching':
            if target['sha'] != cmd['sha']:
                target.setdefault('superseded', []).append(target['sha'])
                target['sha'] = cmd['sha']
                target['workflows'] = {}
            # Preserve budget and deadline across repair pushes and repeated arm calls.
        else:
            old = target
            target = {'key': cmd['key'], 'sha': cmd['sha'], 'status': 'watching',
                      'startedAt': now.isoformat(), 'expiresAt': (now + dt.timedelta(hours=6)).isoformat(),
                      'fixAttempts': 0, 'fixFingerprints': [], 'workflows': {}}
            if old:
                targets.remove(old)
            targets.append(target)
        target.update({k: cmd[k] for k in ('branch', 'pr', 'evidence') if k in cmd})
        for workflow in cmd['expected']:
            target['workflows'].setdefault(workflow, {'status': 'pending', 'misses': 0})
    elif op in ('observe', 'attempt', 'finish'):
        if not target or target['status'] != 'watching':
            raise ValueError('target must be watching')
        if cmd.get('sha') != target['sha']:
            raise ValueError('stale SHA; inspect and arm the actual latest SHA first')
        if op == 'finish':
            if cmd['status'] not in TERMINAL - {'success'} or not cmd.get('reason'):
                raise ValueError('finish needs terminal status and reason; success requires observations')
            target.update(status=cmd['status'], reason=cmd['reason'])
        elif op == 'attempt':
            fingerprint = cmd['fingerprint']
            if fingerprint in target['fixFingerprints']:
                raise ValueError('duplicate failure fingerprint; do not repeat the repair')
            if target['fixAttempts'] >= 2 or now >= stamp(target['expiresAt']):
                raise ValueError('repair budget or deadline exhausted')
            target['fixAttempts'] += 1
            target['fixFingerprints'].append(fingerprint)
        else:
            workflow = target['workflows'][cmd['workflow']]
            status = cmd['status']
            if status not in ('missing', 'queued', 'in_progress', 'success', 'failure', 'cancelled', 'skipped'):
                raise ValueError('unsupported workflow status')
            if status == 'missing':
                # Count only spaced heartbeat checks, never the initial immediate lookup.
                previous = stamp(workflow.get('lastMissingAt', target['startedAt']))
                if cmd.get('scheduledCheck') and now - previous >= dt.timedelta(minutes=60):
                    workflow['misses'] += 1
                    workflow['lastMissingAt'] = now.isoformat()
                if workflow['misses'] >= 2:
                    target.update(status='blocked', reason='expected workflow not discovered after two hourly checks')
            else:
                if not cmd.get('runId') or not cmd.get('runAttempt'):
                    raise ValueError('observations require runId and runAttempt')
                if workflow.get('runId') == cmd['runId'] and cmd['runAttempt'] < workflow.get('runAttempt', 0):
                    raise ValueError('stale run attempt')
                workflow.update(status=status, runId=cmd['runId'], runAttempt=cmd['runAttempt'], misses=0)
                if status == 'skipped':
                    target.update(status='blocked', reason='expected workflow skipped')
                elif status == 'failure' and target['fixAttempts'] >= 2:
                    target.update(status='blocked', reason='two repair attempts exhausted')
            if target['status'] == 'watching' and all(w['status'] == 'success' for w in target['workflows'].values()):
                target.update(status='success', reason='all expected workflows succeeded')
            elif target['status'] == 'watching' and all(w['status'] in ('success', 'cancelled') for w in target['workflows'].values()):
                target.update(status='cancelled', reason='cancelled; no relevant runs remain')
    elif op != 'reconcile':
        raise ValueError('unknown operation')
    for item in targets:
        if item['status'] == 'watching' and now >= stamp(item['expiresAt']):
            item.update(status='blocked', reason='six-hour deadline expired')
    active = [t['key'] for t in targets if t['status'] == 'watching']
    state['mode'] = 'watching' if active else ('blocked' if any(t['status'] == 'blocked' for t in targets) else 'idle')
    state['updatedAt'] = now.isoformat()
    return {'desiredAutomationStatus': 'ACTIVE' if active else 'PAUSED', 'activeTargets': active,
            'schedulerUpdated': False}

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--state', required=True)
    parser.add_argument('--now', help='UTC ISO timestamp for isolated tests only')
    parser.add_argument('--dry-run', action='store_true')
    args = parser.parse_args()
    import sys
    cmd = json.load(sys.stdin)
    path = Path(args.state)
    path.parent.mkdir(parents=True, exist_ok=True)
    with open(str(path) + '.lock', 'a') as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        state = json.loads(path.read_text()) if path.exists() else {'version': 1, 'targets': []}
        now = stamp(args.now) if args.now else dt.datetime.now(dt.timezone.utc)
        result = apply(state, cmd, now)
        if not args.dry_run:
            with tempfile.NamedTemporaryFile(mode='w', dir=path.parent, delete=False) as tmp:
                json.dump(state, tmp, ensure_ascii=False, indent=2)
                tmp.write('\n')
                tmp.flush()
                os.fsync(tmp.fileno())
            os.replace(tmp.name, path)
        print(json.dumps({'decision': result, 'state': state}, ensure_ascii=False))

if __name__ == '__main__':
    main()
