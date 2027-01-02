#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "56c18e57979eb34dca3b9b7dfc5a161c8abd90678c10caa60ce6d86b2d31ae48", "source_sha256": "d2fda1869fc39cd4a562ee3eeab4ba4b35b0153a9c97fd430aa3eb5b129d1177", "target_language": "javascript"}
// __init__.py — portiert nach javascript
// Quelle: python, Manager: __init__.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

// -*- test-case-name: twisted.trial._dist.test -*-
// Copyright (c) Twisted Matrix Laboratories.
// See LICENSE for details.

/**
 * This package implements the distributed Trial test runner:
 *
 * - The `twisted.trial._dist.disttrial` module implements a test runner which
 *   runs in a manager process and can launch additional worker processes in
 *   which to run tests and gather up results from all of them.
 *
 * - The `twisted.trial._dist.options` module defines command line options used
 *   to configure the distributed test runner.
 *
 * - The `twisted.trial._dist.managercommands` module defines AMP commands
 *   which are sent from worker processes back to the manager process to report
 *   the results of tests.
 *
 * - The `twisted.trial._dist.workercommands` module defines AMP commands which
 *   are sent from the manager process to the worker processes to control the
 *   execution of tests there.
 *
 * - The `twisted.trial._dist.distreporter` module defines a proxy for
 *   `twisted.trial.itrial.IReporter` which enforces the typical requirement
 *   that results be passed to a reporter for only one test at a time, allowing
 *   any reporter to be used with despite disttrial's simultaneously running
 *   tests.
 *
 * - The `twisted.trial._dist.workerreporter` module implements a
 *   `twisted.trial.itrial.IReporter` which is used by worker processes and
 *   reports results back to the manager process using AMP commands.
 *
 * - The `twisted.trial._dist.workertrial` module is a runnable script which is
 *   the main point for worker processes.
 *
 * - The `twisted.trial._dist.worker` process defines the manager's AMP
 *   protocol for accepting results from worker processes and a process protocol
 *   for use running workers as local child processes (as opposed to
 *   distributing them to another host).
 *
 * @since: 12.3
 */

// File descriptors numbers used to set up pipes with the worker.
const WORKER_AMP_STDIN = 3;
const WORKER_AMP_STDOUT = 4;
