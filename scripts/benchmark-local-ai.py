#!/usr/bin/env python3
"""Opt-in macOS benchmark: synthetic prompt only; existing verified model, no network."""
import argparse
import hashlib
import json
import os
import pathlib
import platform
import re
import statistics
import subprocess
import tempfile

MODEL = pathlib.Path.home() / 'Library/Application Support/Asternod/Models/qwen2.5-coder-1.5b-instruct-q4_k_m.gguf'
SHA256 = 'cc324af070c2ecbfd324a30884d2f951a7ff756aba85cb811a6ec436933bb046'
PROMPT = '''<|im_start|>system
Generate a factual Git commit message. Output one JSON object with title and body. Title: main functional change, preferably under 72 characters. Body: concrete changed behavior and tests. Only +/- lines are changes, not context. No invented facts. Write in English.
<|im_end|>
<|im_start|>user
Files staged: M Sources/Cache.swift, A Tests/CacheTests.swift
Diff:
diff --git a/Sources/Cache.swift b/Sources/Cache.swift
-return entries[key]?.value
+guard let entry = entries[key], entry.expires > now else { return nil }
+return entry.value
+XCTAssertNil(cache.get("expired", now: 2))
<|im_end|>
<|im_start|>assistant
'''
SCHEMA = {'type': 'object', 'properties': {'title': {'type': 'string'}, 'body': {'type': 'string'}}, 'required': ['title', 'body'], 'additionalProperties': False}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--runs', type=int, default=3, choices=range(1, 11))
    args = parser.parse_args()
    if platform.system() != 'Darwin':
        parser.error('This benchmark uses macOS /usr/bin/time -l.')
    engine = next((p for p in (pathlib.Path('/opt/homebrew/bin/llama-completion'), pathlib.Path('/usr/local/bin/llama-completion')) if p.is_file()), None)
    if engine is None or not MODEL.is_file():
        parser.error('Install the optional local model and engine from Asternod settings first; nothing will be downloaded.')
    digest = hashlib.sha256()
    with MODEL.open('rb') as handle:
        for chunk in iter(lambda: handle.read(1048576), b''):
            digest.update(chunk)
    if digest.hexdigest() != SHA256:
        parser.error('The installed model hash is not the pinned model.')
    count = os.cpu_count() or 1
    threads = max(1, min(4, count // 2)) if platform.machine() == 'arm64' else max(1, min(8, count - 1))
    needed = len(PROMPT.encode('utf-8')) + 512 + 256
    context = next(n for n in (2048, 4096, 8192, 16384, 32768) if n >= needed)
    configs = {'baseline (32K, auto)': (32768, None), 'adaptive': (context, threads)}
    results = {name: [] for name in configs}
    outputs = {name: [] for name in configs}
    with tempfile.TemporaryDirectory(prefix='asternod-benchmark-') as directory:
        prompt = pathlib.Path(directory) / 'prompt.txt'
        prompt.write_text(PROMPT, encoding='utf-8')
        prompt.chmod(0o600)
        for _ in range(args.runs):
            for name, (ctx, num_threads) in configs.items():
                cmd = ['/usr/bin/time', '-l', str(engine), '-m', str(MODEL), '--file', str(prompt), '--no-conversation', '--no-display-prompt', '--offline', '--no-escape', '--color', 'off', '--ctx-size', str(ctx), '--no-context-shift', '--n-predict', '512', '--temp', '0.1', '--seed', '42', '--json-schema', json.dumps(SCHEMA)]
                if num_threads is not None:
                    cmd += ['--threads', str(num_threads), '--threads-batch', str(num_threads)]
                run = subprocess.run(cmd, cwd=directory, env={'PATH': '/usr/bin:/bin', 'HOME': directory, 'TMPDIR': directory, 'LANG': 'en_US.UTF-8'}, stdin=subprocess.DEVNULL, capture_output=True, timeout=180, check=True)
                report = run.stderr.decode()
                resident = re.search(r'(\d+)\s+maximum resident set size', report)
                footprint = re.search(r'(\d+)\s+peak memory footprint', report)
                time = re.search(r'([\d.]+) real\s+([\d.]+) user\s+([\d.]+) sys', report)
                if not resident or not footprint or not time:
                    raise RuntimeError('Could not parse macOS time report')
                data = json.loads(run.stdout.decode().strip().removesuffix('[end of text]').strip())
                if not data['title']:
                    raise RuntimeError('Empty generated message')
                outputs[name].append(data)
                results[name].append((int(resident.group(1))/1048576, int(footprint.group(1))/1048576, float(time.group(1)), float(time.group(2)) + float(time.group(3))))
    print(f'Platform: {platform.machine()}, {count} logical CPUs. Synthetic prompt, {args.runs} runs/configuration.')
    print('Configuration, median RSS MiB, median footprint MiB, elapsed seconds, CPU seconds')
    for name, values in results.items():
        print(name + ', ' + ', '.join(f'{statistics.median(column):.2f}' for column in zip(*values)))
    print('Identical generated messages across settings:', outputs['baseline (32K, auto)'] == outputs['adaptive'])


if __name__ == '__main__':
    main()
