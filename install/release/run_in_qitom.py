"""Runs a task of the release (ITOM_SETUP_RELEASE) inside qitom of a build folder.

qitom is started with run=qitom_release_task.py. The task writes its output to
<output-dir>/log.txt (printed here while it runs) and its result to
<output-dir>/status.json, then it terminates qitom. If qitom does not finish within
--timeout seconds, it is killed and the task fails.

Usage (called by itom_setup_release_steps.cmake):
    python run_in_qitom.py --qitom <build>/itom/qitom.exe --task pythontests|docs|website
        --source-dir <itomProject> --binary-dir <build> --output-dir <dir> [--timeout <s>]
        [--doxygen <doxygen.exe>]

Exit code: 0 if the task succeeded, else 1.
"""

import argparse
import json
import os
import re
import subprocess
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
TASKS = ("pythontests", "docs", "website")


def load_env_script(path, env):
    """applies the 'set "NAME=VALUE"' lines of itom_external_env.bat (PATH of the
    externals, needed by the qitom.exe of a build folder)"""
    pattern = re.compile(r'^\s*set\s+"?([A-Za-z_][A-Za-z0-9_]*)=(.*?)"?\s*$', re.IGNORECASE)
    with open(path, encoding="utf-8", errors="replace") as f:
        for line in f:
            m = pattern.match(line)
            if m:
                value = re.sub(
                    r"%([A-Za-z_][A-Za-z0-9_]*)%", lambda v: env.get(v.group(1), ""), m.group(2)
                )
                env[m.group(1)] = value


class LogTail:
    """prints the new lines of a growing log file"""

    def __init__(self, path):
        self.path = path
        self.pos = 0

    def print_new(self):
        if not os.path.isfile(self.path):
            return
        with open(self.path, encoding="utf-8", errors="replace") as f:
            f.seek(self.pos)
            text = f.read()
            self.pos = f.tell()
        if text:
            sys.stdout.write(text)
            sys.stdout.flush()


def kill_tree(proc):
    if os.name == "nt":
        subprocess.call(
            ["taskkill", "/T", "/F", "/PID", str(proc.pid)],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
    else:
        proc.kill()
    try:
        proc.wait(30)
    except subprocess.TimeoutExpired:
        pass


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--qitom", required=True)
    parser.add_argument("--task", required=True, choices=TASKS)
    parser.add_argument("--source-dir", required=True)
    parser.add_argument("--binary-dir", required=True)
    parser.add_argument("--output-dir", required=True)
    parser.add_argument("--timeout", type=int, default=10800)
    parser.add_argument("--doxygen", default="")
    args = parser.parse_args()

    qitom = os.path.abspath(args.qitom)
    if not os.path.isfile(qitom):
        print("qitom not found: %s" % qitom)
        return 1

    out = os.path.abspath(args.output_dir)
    os.makedirs(out, exist_ok=True)
    status_file = os.path.join(out, "status.json")
    log_file = os.path.join(out, "log.txt")
    for f in (status_file, log_file):
        if os.path.exists(f):
            os.remove(f)

    env = dict(os.environ)
    env_script = os.path.join(args.binary_dir, "external", "itom_external_env.bat")
    if os.path.isfile(env_script):
        load_env_script(env_script, env)
    env["PATH"] = os.path.dirname(qitom) + os.pathsep + env.get("PATH", "")
    env.update(
        {
            "ITOM_RELEASE_TASK": args.task,
            "ITOM_RELEASE_STATUS": status_file,
            "ITOM_RELEASE_LOG": log_file,
            "ITOM_RELEASE_SOURCE_DIR": os.path.abspath(args.source_dir),
            "ITOM_RELEASE_BINARY_DIR": os.path.abspath(args.binary_dir),
            "ITOM_RELEASE_DOXYGEN": args.doxygen,
            "ITOM_RELEASE_EXIT": "1",
        }
    )

    cmd = [qitom, "run=" + os.path.join(HERE, "qitom_release_task.py"), "log=" + out]
    print("starting: %s" % " ".join(cmd), flush=True)
    proc = subprocess.Popen(cmd, cwd=os.path.dirname(qitom), env=env)

    tail = LogTail(log_file)
    deadline = time.time() + args.timeout
    timed_out = False
    while proc.poll() is None:
        tail.print_new()
        if time.time() > deadline:
            timed_out = True
            kill_tree(proc)
            break
        time.sleep(2)
    tail.print_new()

    if timed_out:
        print("\n%s: timeout after %d s, qitom was killed" % (args.task, args.timeout))
        return 1

    if not os.path.isfile(status_file):
        print(
            "\n%s: qitom ended (exit code %s) without a result, see %s"
            % (args.task, proc.returncode, os.path.join(out, "itomlog.txt"))
        )
        return 1

    with open(status_file, encoding="utf-8") as f:
        status = json.load(f)
    print("\n{}: {} - {}".format(args.task, "OK" if status.get("ok") else "FAILED", status.get("message")))
    return 0 if status.get("ok") else 1


if __name__ == "__main__":
    sys.exit(main())
