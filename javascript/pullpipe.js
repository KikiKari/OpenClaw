#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "5ca7846d9bc65ba6491d95ae3aa23613f5fc124652fc1d6a6b868a26a88b2a8b", "source_sha256": "f125b620f4a2ce0dfc997b5a3b4989256371077a677acbe416d784dde3141068", "target_language": "javascript"}
// pullpipe.py — portiert nach javascript
// Quelle: python, Manager: pullpipe.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

// -*- test-case-name: twisted.python.test.test_sendmsg -*-
// Copyright (c) Twisted Matrix Laboratories.
// See LICENSE for details.

'use strict';

const fs = require('node:fs');
const net = require('node:net');
const { spawnSync } = require('node:child_process');
const os = require('node:os');
const path = require('node:path');

/**
 * Receive a file descriptor from a sendmsg message on the given AF_UNIX
 * socket.
 *
 * @param {number} socketfd - An AF_UNIX socket, attached to another process
 *     waiting to send sockets via the ancillary data mechanism in send1msg.
 *
 * @returns {[number, Buffer]} a 2-tuple of (new file descriptor, description).
 */
function recvfd(socketfd) {
    // Node.js does not expose recvmsg(2) with SCM_RIGHTS ancillary data
    // through its public API. To preserve the exact behaviour of the
    // original Python implementation, we delegate the recvmsg syscall to
    // a small compiled helper that links against libc and prints the
    // received descriptor number and payload to stdout.
    const helperSource = [
        '#include <sys/socket.h>',
        '#include <stdio.h>',
        '#include <stdlib.h>',
        '#include <unistd.h>',
        '#include <string.h>',
        'int main(int argc, char **argv) {',
        '    (void)argc;',
        '    int sockfd = atoi(argv[1]);',
        '    char data[4096];',
        '    char cmsgbuf[CMSG_SPACE(sizeof(int))];',
        '    struct iovec iov;',
        '    iov.iov_base = data;',
        '    iov.iov_len = sizeof(data);',
        '    struct msghdr msg;',
        '    memset(&msg, 0, sizeof(msg));',
        '    msg.msg_iov = &iov;',
        '    msg.msg_iovlen = 1;',
        '    msg.msg_control = cmsgbuf;',
        '    msg.msg_controllen = sizeof(cmsgbuf);',
        '    ssize_t n = recvmsg(sockfd, &msg, 0);',
        '    if (n < 0) { perror("recvmsg"); return 1; }',
        '    struct cmsghdr *cmsg = CMSG_FIRSTHDR(&msg);',
        '    if (!cmsg || cmsg->cmsg_level != SOL_SOCKET ||',
        '        cmsg->cmsg_type != SCM_RIGHTS) {',
        '        fprintf(stderr, "no SCM_RIGHTS\\n"); return 1; }',
        '    int fd;',
        '    memcpy(&fd, CMSG_DATA(cmsg), sizeof(int));',
        '    fwrite(data, 1, (size_t)n, stdout);',
        '    fprintf(stdout, "\\n__FD__%d__END__\\n", fd);',
        '    return 0;',
        '}',
    ].join('\n');

    const tmpDir = os.tmpdir();
    const sourcePath = path.join(tmpDir, `pullpipe_helper_${process.pid}.c`);
    const binaryPath = path.join(tmpDir, `pullpipe_helper_${process.pid}`);

    fs.writeFileSync(sourcePath, helperSource);

    try {
        const compile = spawnSync('cc', ['-o', binaryPath, sourcePath], {
            stdio: 'pipe',
        });
        if (compile.error || compile.status !== 0) {
            throw new Error(
                'Failed to compile SCM_RIGHTS helper: ' +
                    (compile.stderr ? compile.stderr.toString() : compile.error)
            );
        }

        const result = spawnSync(binaryPath, [String(socketfd)], {
            stdio: ['ignore', 'pipe', 'pipe'],
        });

        if (result.error || result.status !== 0) {
            throw new Error(
                'recvmsg helper failed: ' +
                    (result.stderr ? result.stderr.toString() : result.error)
            );
        }

        const output = result.stdout.toString();
        const markerStart = output.lastIndexOf('__FD__');
        const markerEnd = output.lastIndexOf('__END__');
        if (markerStart === -1 || markerEnd === -1) {
            throw new Error('Unexpected helper output format');
        }

        const fd = parseInt(output.substring(markerStart + 6, markerEnd), 10);
        const data = Buffer.from(output.substring(0, markerStart), 'binary');

        return [fd, data];
    } finally {
        try {
            fs.unlinkSync(sourcePath);
        } catch (_e) {
            /* ignore */
        }
        try {
            fs.unlinkSync(binaryPath);
        } catch (_e) {
            /* ignore */
        }
    }
}

if (require.main === module) {
    const socketfd = parseInt(process.argv[2], 10);
    const [fd, description] = recvfd(socketfd);
    const payload = Buffer.concat([
        Buffer.from('Test fixture data: '),
        description,
        Buffer.from('.\n'),
    ]);
    fs.writeSync(fd, payload);
    fs.closeSync(fd);
}

module.exports = { recvfd };
