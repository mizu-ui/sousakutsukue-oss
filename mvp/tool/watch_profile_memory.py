"""Read process/system memory alongside a stage-16 Windows Profile JSONL."""
import argparse
import ctypes as c
from ctypes import wintypes as win
from datetime import datetime, timezone
import json
from pathlib import Path
import time


class ProcessMemory(c.Structure):
    _fields_ = [("cb", win.DWORD), ("page_faults", win.DWORD)] + [
        (name, c.c_size_t) for name in (
            "peak_ws", "working_set", "peak_paged_pool", "paged_pool",
            "peak_nonpaged_pool", "nonpaged_pool", "pagefile_usage",
            "peak_pagefile_usage", "private_bytes", "private_working_set",
        )
    ] + [("shared_commit", c.c_uint64)]


class SystemMemory(c.Structure):
    _fields_ = [("cb", win.DWORD)] + [
        (name, c.c_size_t) for name in (
            "commit_total", "commit_limit", "commit_peak", "physical_total",
            "physical_available", "system_cache", "kernel_total", "kernel_paged",
            "kernel_nonpaged", "page_size",
        )
    ] + [(name, win.DWORD) for name in ("handles", "processes", "threads")]



class BasicJobLimits(c.Structure):
    _fields_ = [
        ("per_process_time", c.c_int64), ("per_job_time", c.c_int64),
        ("flags", win.DWORD), ("minimum_ws", c.c_size_t),
        ("maximum_ws", c.c_size_t), ("active_process_limit", win.DWORD),
        ("affinity", c.c_size_t), ("priority", win.DWORD), ("scheduler", win.DWORD),
    ]


class ExtendedJobLimits(c.Structure):
    _fields_ = [("basic", BasicJobLimits), ("io", c.c_uint64 * 6)] + [
        (name, c.c_size_t) for name in (
            "process_memory", "job_memory", "peak_process", "peak_job",
        )
    ]


def limit_process(kernel, process, limit_mib):
    kernel.CreateJobObjectW.argtypes = [c.c_void_p, win.LPCWSTR]
    kernel.CreateJobObjectW.restype = win.HANDLE
    kernel.SetInformationJobObject.argtypes = [win.HANDLE, c.c_int, c.c_void_p, win.DWORD]
    kernel.AssignProcessToJobObject.argtypes = [win.HANDLE, win.HANDLE]
    job = kernel.CreateJobObjectW(None, None)
    if not job:
        raise c.WinError(c.get_last_error())
    limits = ExtendedJobLimits()
    limits.basic.flags = 0x100  # JOB_OBJECT_LIMIT_PROCESS_MEMORY
    limits.process_memory = limit_mib * 1024 * 1024
    # JobObjectExtendedLimitInformation
    if not kernel.SetInformationJobObject(job, 9, c.byref(limits), c.sizeof(limits)):
        error = c.get_last_error()
        kernel.CloseHandle(job)
        raise c.WinError(error)
    if not kernel.AssignProcessToJobObject(job, process):
        error = c.get_last_error()
        kernel.CloseHandle(job)
        raise c.WinError(error)
    return job

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("profile", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--interval", type=float, default=5)
    parser.add_argument("--limit-mib", type=int)
    parser.add_argument("--gate", type=Path)
    args = parser.parse_args()
    if bool(args.limit_mib) != bool(args.gate) or (args.limit_mib is not None and args.limit_mib <= 0):
        parser.error("--limit-mib and a fresh --gate path must be supplied together")

    psapi = c.WinDLL("psapi", use_last_error=True)
    kernel = c.WinDLL("kernel32", use_last_error=True)
    kernel.OpenProcess.argtypes = [win.DWORD, win.BOOL, win.DWORD]
    kernel.OpenProcess.restype = win.HANDLE
    kernel.CloseHandle.argtypes = [win.HANDLE]
    kernel.WaitForSingleObject.argtypes = [win.HANDLE, win.DWORD]
    kernel.WaitForSingleObject.restype = win.DWORD
    kernel.GetExitCodeProcess.argtypes = [win.HANDLE, c.POINTER(win.DWORD)]
    kernel.QueryInformationJobObject.argtypes = [
        win.HANDLE, c.c_int, c.c_void_p, win.DWORD, c.POINTER(win.DWORD),
    ]
    psapi.GetProcessMemoryInfo.argtypes = [win.HANDLE, c.POINTER(ProcessMemory), win.DWORD]
    psapi.GetPerformanceInfo.argtypes = [c.POINTER(SystemMemory), win.DWORD]
    deadline = time.monotonic() + 180
    while not args.profile.exists() or not args.profile.stat().st_size:
        if time.monotonic() > deadline:
            raise SystemExit("Profile did not start within 180 seconds")
        time.sleep(0.25)

    with args.profile.open(encoding="utf-8") as source, args.output.open("x", encoding="utf-8") as output:
        event = json.loads(source.readline())
        pid = event["pid"]
        # Query information and wait on exactly the process that emitted this run's marker.
        rights = 0x1000 | 0x00100000  # PROCESS_QUERY_LIMITED_INFORMATION | SYNCHRONIZE
        if args.limit_mib:
            if event["stage"] != "start" or args.gate.exists():
                raise SystemExit("Memory caps require a new audit process waiting at start")
            rights |= 0x100 | 0x1  # PROCESS_SET_QUOTA | PROCESS_TERMINATE for job assignment
        process = kernel.OpenProcess(rights, False, pid)
        if not process:
            raise c.WinError(c.get_last_error())
        job = None
        try:
            if args.limit_mib:
                job = limit_process(kernel, process, args.limit_mib)
                with args.gate.open("x") as gate:
                    gate.write(str(pid))
            previous = None
            next_interval = 0.0
            while kernel.WaitForSingleObject(process, 0) == 258:
                while True:
                    position = source.tell()
                    row = source.readline()
                    if not row.endswith("\n"):
                        source.seek(position)
                        break
                    event = json.loads(row)
                now = time.monotonic()
                stage = event["stage"]
                if stage != previous or now >= next_interval:
                    p = ProcessMemory()
                    s = SystemMemory()
                    p.cb, s.cb = c.sizeof(p), c.sizeof(s)
                    if not psapi.GetProcessMemoryInfo(process, c.byref(p), p.cb):
                        if kernel.WaitForSingleObject(process, 0) != 258:
                            break
                        raise c.WinError(c.get_last_error())
                    if not psapi.GetPerformanceInfo(c.byref(s), s.cb):
                        raise c.WinError(c.get_last_error())
                    print(json.dumps({
                        "pid": pid,
                        "utc": datetime.now(timezone.utc).isoformat(),
                        "latest_stage": stage,
                        "private_limit_mib": args.limit_mib,
                        "working_set": p.working_set,
                        "private_bytes": p.private_bytes,
                        "private_working_set": p.private_working_set,
                        "shared_commit": p.shared_commit,
                        "system_commit": s.commit_total * s.page_size,
                        "system_commit_limit": s.commit_limit * s.page_size,
                        "physical_total": s.physical_total * s.page_size,
                        "physical_available": s.physical_available * s.page_size,
                    }), file=output, flush=True)
                    previous, next_interval = stage, now + args.interval
                if stage == "complete":
                    break
                time.sleep(0.25)
            summary = {"pid": pid, "finished_at": event["stage"]}
            if kernel.WaitForSingleObject(process, 0) == 0:
                code = win.DWORD()
                if not kernel.GetExitCodeProcess(process, c.byref(code)):
                    raise c.WinError(c.get_last_error())
                summary["process_exit_code"] = code.value
            if job:
                limits = ExtendedJobLimits()
                if not kernel.QueryInformationJobObject(
                    job, 9, c.byref(limits), c.sizeof(limits), None,
                ):
                    raise c.WinError(c.get_last_error())
                summary["job_peak_process_bytes"] = limits.peak_process
            with args.output.with_suffix(".summary.json").open("x", encoding="utf-8") as result:
                json.dump(summary, result)
                result.write("\n")
        finally:
            if job:
                kernel.CloseHandle(job)
            kernel.CloseHandle(process)


if __name__ == "__main__":
    main()
