#!/usr/bin/env python3
"""Measured stage progress and periodic status for otherwise quiet tools."""
import argparse
import queue
import subprocess
import threading
import time
import re
import os
import signal


def report(stage, done, total, detail):
    percent = min(100, done * 100 // total) if total else 0
    print(f"QB64_PROGRESS: {percent}% | {stage} | {detail}", flush=True)


def run(command, stage, completed, total, detail, interval=5):
    start = time.monotonic()
    native_steps = [0, 0]
    def status(done):
        if done == completed and native_steps[1]:
            finished, count = native_steps
            report(stage, min(finished, count - 1), count,
                   f'{finished}/{count} build steps; {int(time.monotonic() - start)}s elapsed')
            return
        report(stage, done, total,
               f"{done}/{total} steps complete; {detail}; {int(time.monotonic() - start)}s in this step")
    status(completed)
    process = subprocess.Popen(command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                               text=True, errors='replace', start_new_session=True)
    def read_output():
        for line in process.stdout:
            print(line, end='', flush=True)
            match = re.match(r'\[(\d+)/(\d+)\]', line)
            if match:
                done, count = map(int, match.groups())
                native_steps[:] = [done, count]
                report(stage, min(done, count - 1), count,
                       f'{done}/{count} build steps; {int(time.monotonic() - start)}s elapsed')
    reader = threading.Thread(target=read_output, daemon=True)
    reader.start()
    def terminate(signum, frame):
        raise SystemExit(128 + signum)
    previous_signal = signal.signal(signal.SIGTERM, terminate) if threading.current_thread() is threading.main_thread() else None
    try:
        while True:
            try:
                code = process.wait(timeout=interval)
                break
            except subprocess.TimeoutExpired:
                status(completed)
        if code == 0:
            reader.join()
            status(completed + 1)
        return code
    finally:
        if process.poll() is None:
            os.killpg(process.pid, signal.SIGTERM)
            try:
                process.wait(timeout=5)
            except subprocess.TimeoutExpired:
                os.killpg(process.pid, signal.SIGKILL)
                process.wait()
        reader.join()
        process.stdout.close()
        if previous_signal is not None:
            signal.signal(signal.SIGTERM, previous_signal)


def unpack(archive, destination, interval=5):
    stage = 'Unpacking tools (first use)'
    report(stage, 0, 1, 'Counting archive entries; no download needed')
    listing = subprocess.run(['tar', '-tf', archive], stdout=subprocess.PIPE, check=True)
    total = len(listing.stdout.splitlines())
    if not total:
        raise ValueError('Tool archive is empty')
    process = subprocess.Popen(['tar', '-xvf', archive, '-C', destination], stdout=subprocess.PIPE)
    events = queue.Queue()
    def read_entries():
        try:
            for _ in process.stdout:
                events.put(1)
        finally:
            events.put(None)
    reader = threading.Thread(target=read_entries, daemon=True)
    reader.start()
    done = 0
    start = last = time.monotonic()
    def status(finished=False):
        # tar announces entries before writing them; reserve 100% for success.
        percent = 100 if finished else min(99, done * 100 // total)
        report(stage, percent, 100,
               f"{done}/{total} archive entries processed; {int(time.monotonic() - start)}s elapsed")
    try:
        while True:
            try:
                event = events.get(timeout=interval)
            except queue.Empty:
                status()
                last = time.monotonic()
                continue
            if event is None:
                break
            done += event
            if time.monotonic() - last >= 0.5:
                status()
                last = time.monotonic()
        code = process.wait()
        if code == 0:
            status(finished=True)
        return code
    finally:
        if process.poll() is None:
            process.terminate()
            process.wait()
        reader.join()
        process.stdout.close()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    actions = parser.add_subparsers(dest='action', required=True)
    extract = actions.add_parser('unpack')
    extract.add_argument('archive')
    extract.add_argument('destination')
    step = actions.add_parser('run')
    step.add_argument('--stage', required=True)
    step.add_argument('--completed', type=int, required=True)
    step.add_argument('--total', type=int, required=True)
    step.add_argument('--detail', required=True)
    step.add_argument('command', nargs=argparse.REMAINDER)
    args = parser.parse_args()
    if args.action == 'unpack':
        return unpack(args.archive, args.destination)
    command = args.command[1:] if args.command[:1] == ['--'] else args.command
    if not command or not 0 <= args.completed < args.total:
        parser.error('A command and valid completed/total step counts are required')
    return run(command, args.stage, args.completed, args.total, args.detail)


if __name__ == '__main__':
    raise SystemExit(main())
