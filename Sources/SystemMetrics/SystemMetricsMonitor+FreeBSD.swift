//===----------------------------------------------------------------------===//
//
// This source file is part of the Swift System Metrics API open source project
//
// Copyright (c) 2025 Apple Inc. and the Swift System Metrics API project authors
// Licensed under Apache License v2.0
//
// See LICENSE.txt for license information
// See CONTRIBUTORS.txt for the list of Swift System Metrics API project authors
//
// SPDX-License-Identifier: Apache-2.0
//
//===----------------------------------------------------------------------===//
#if os(FreeBSD)
import Glibc

extension SystemMetricsMonitorDataProvider: SystemMetricsProvider {
    /// Collect current system metrics data.
    ///
    /// On FreeBSD, this delegates to the static `freeBSDSystemMetrics()` function.
    ///
    /// - Returns: Current system metrics, or `nil` if collection failed.
    package func data() async -> SystemMetricsMonitor.Data? {
        Self.freeBSDSystemMetrics()
    }

    /// Collect system metrics data on FreeBSD.
    ///
    /// Data Sources:
    ///
    /// - `kinfo_getproc(3)` (the `kern.proc.pid` sysctl) - Memory, start time,
    ///   CPU time, thread count and page faults
    /// - `kinfo_getfile(3)` (the `kern.proc.filedesc` sysctl) - Count of open
    ///   file descriptors
    /// - `getrlimit(RLIMIT_NOFILE)` - Maximum file descriptors limit
    ///
    /// Unlike Linux, this needs no `/proc`, which FreeBSD does not mount by
    /// default.
    ///
    /// - Returns: Collected metrics, or `nil` if collection failed.
    package static func freeBSDSystemMetrics() -> SystemMetricsMonitor.Data? {
        let pid = getpid()
        guard let process = kinfo_getproc(pid) else { return nil }
        defer { free(process) }
        let info = process.pointee

        func seconds(_ time: timeval) -> Double {
            Double(time.tv_sec) + Double(time.tv_usec) / 1_000_000.0
        }

        var fileCount: Int32 = 0
        guard let files = kinfo_getfile(pid, &fileCount) else { return nil }
        defer { free(files) }
        // Entries with a negative `kf_fd` are the working and root
        // directories, the text file and the like, not descriptors.
        let openFileDescriptors = UnsafeBufferPointer(start: files, count: Int(fileCount))
            .filter { $0.kf_fd >= 0 }
            .count

        var limit = rlimit()
        guard getrlimit(RLIMIT_NOFILE, &limit) == 0 else { return nil }

        return .init(
            virtualMemoryBytes: Int(info.ki_size),
            residentMemoryBytes: Int(info.ki_rssize) * Int(getpagesize()),
            startTimeSeconds: seconds(info.ki_start),
            cpuSeconds: seconds(info.ki_rusage.ru_utime) + seconds(info.ki_rusage.ru_stime),
            maxFileDescriptors: Int(limit.rlim_cur),
            openFileDescriptors: openFileDescriptors,
            threadCount: Int(info.ki_numthreads),
            minorPageFaults: Int(info.ki_rusage.ru_minflt),
            majorPageFaults: Int(info.ki_rusage.ru_majflt)
        )
    }
}
#endif
