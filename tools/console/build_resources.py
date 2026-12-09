"""Resource limits shared by the bootstrap and game builds (Linux/WSL)."""
import math
import os
from pathlib import Path


def job_option(value):
    if str(value).lower() == 'auto':
        return 'auto'
    try:
        count = int(value)
        if count > 0:
            return str(count)
    except (ValueError, TypeError):
        pass
    raise ValueError('jobs must be auto or a positive integer')


def auto_jobs():
    cpus = len(os.sched_getaffinity(0)) if hasattr(os, 'sched_getaffinity') else (os.cpu_count() or 1)
    memory = None
    try:
        info = dict(line.split(':', 1) for line in Path('/proc/meminfo').read_text().splitlines())
        memory = int(info['MemAvailable'].split()[0]) * 1024
    except (OSError, KeyError, ValueError):
        pass
    # v2 and v1 limits, including nested cgroups visible in this mount namespace.
    roots = [Path('/sys/fs/cgroup')]
    try:
        for line in Path('/proc/self/cgroup').read_text().splitlines():
            _, controllers, relative = line.split(':', 2)
            roots.append(Path('/sys/fs/cgroup') / relative.lstrip('/'))
            for controller in controllers.split(','):
                roots.append(Path('/sys/fs/cgroup') / controller / relative.lstrip('/'))
    except (OSError, ValueError):
        pass
    for root in list(roots):
        roots.extend(p for p in root.parents if p.is_relative_to('/sys/fs/cgroup'))
    for root in set(roots):
        for limit_file, usage_file in [('memory.max', 'memory.current'), ('memory.limit_in_bytes', 'memory.usage_in_bytes')]:
            try:
                limit = int((root / limit_file).read_text()) - int((root / usage_file).read_text())
                memory = min(memory, limit) if memory is not None else limit
            except (OSError, ValueError):
                pass
        try:
            quota, period = (root / 'cpu.max').read_text().split()
            if quota != 'max':
                cpus = min(cpus, max(1, math.floor(int(quota) / int(period))))
        except (OSError, ValueError, ZeroDivisionError):
            pass
        try:
            quota = int((root / 'cpu.cfs_quota_us').read_text())
            period = int((root / 'cpu.cfs_period_us').read_text())
            if quota > 0:
                cpus = min(cpus, max(1, quota // period))
        except (OSError, ValueError, ZeroDivisionError):
            pass
    if memory is None:
        return min(cpus, 2)
    return max(1, min(cpus, (memory - 1024**3) // (2 * 1024**3)))


def jobs(value='auto'):
    value = job_option(value)
    return auto_jobs() if value == 'auto' else int(value)


if __name__ == '__main__':
    import sys
    print(jobs(sys.argv[1] if len(sys.argv) > 1 else 'auto'))
