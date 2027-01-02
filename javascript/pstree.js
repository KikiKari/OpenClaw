#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "ed746705f2484cd157b1b3f7ef40c89ed1ec2d830943f3eba990d9d0fb66dc84", "source_sha256": "f6f630ab06676c6e952c4e701a2794a8b5b75983f38e755312c4a9af35f1b8a1", "target_language": "javascript"}
// pstree.py — portiert nach javascript
// Quelle: python, Manager: pstree.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

// Copyright (c) 2009, Giampaolo Rodola'. All rights reserved.
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

/**
 * Similar to 'ps aux --forest' on Linux, prints the process list
 * as a tree structure.
 *
 * $ node scripts/pstree.js
 * 0 ?
 * |- 1 init
 * | |- 289 cgmanager
 * | |- 616 upstart-socket-bridge
 * | |- 628 rpcbind
 * | |- 892 upstart-file-bridge
 * | |- 907 dbus-daemon
 * | |- 978 avahi-daemon
 * | | `_ 979 avahi-daemon
 * | |- 987 NetworkManager
 * | | |- 2242 dnsmasq
 * | `_ 10699 dhclient
 * | |- 993 polkitd
 * | |- 1061 getty
 * | |- 1066 su
 * | | `_ 1190 salt-minion...
 * ...
 */

'use strict';

const { spawnSync } = require('child_process');

const psutil = require('psutil');

function printTree(parent, tree, indent = '') {
  let name = '?';
  try {
    name = psutil.Process(parent).name();
  } catch (err) {
    name = '?';
  }
  process.stdout.write(`${parent} ${name}\n`);
  if (!(parent in tree)) {
    return;
  }
  const children = tree[parent].slice(0, -1);
  for (const child of children) {
    process.stdout.write(`${indent}|- `);
    printTree(child, tree, indent + '| ');
  }
  const child = tree[parent][tree[parent].length - 1];
  process.stdout.write(`${indent}*_ `);
  printTree(child, tree, indent + '  ');
}

function main() {
  // construct a dict where 'values' are all the processes
  // having 'key' as their parent
  const tree = new Map();
  for (const p of psutil.process_iter()) {
    try {
      tree.set(p.ppid(), p.pid);
    } catch (err) {
      // NoSuchProcess, ZombieProcess
    }
  }
  // on systems supporting PID 0, PID 0's parent is usually 0
  if (tree.has(0) && tree.get(0) !== undefined) {
    tree.delete(0);
  }
  printTree(Math.min(...tree.keys()), tree);
}

main();
