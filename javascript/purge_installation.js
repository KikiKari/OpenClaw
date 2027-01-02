#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "d3f81fbb739781ba34f8a3815444db416f3dbdf8e6a26b1aee41405946a4195e", "source_sha256": "331610bc46a21cc22f179bdb2732d4f780827398960ca0f5332731fc4798fb0f", "target_language": "javascript"}
// purge_installation.py — portiert nach javascript
// Quelle: python, Manager: purge_installation.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

/**
 * Copyright (c) 2009 Giampaolo Rodola'. All rights reserved.
 * Use of this source code is governed by a BSD-style license that can be
 * found in the LICENSE file.
 */

/**
 * Purge psutil installation by removing psutil-related files and
 * directories found in site-packages directories. This is needed mainly
 * because sometimes "import psutil" imports a leftover installation
 * from site-packages directory instead of the main working directory.
 */

const fs = require('fs');
const path = require('path');
const os = require('os');

const PKGNAME = 'psutil';

/**
 * Removes a file or directory.
 * @param {string} path - The absolute path to remove.
 */
function rmpath(filePath) {
    if (fs.existsSync(filePath)) {
        if (fs.statSync(filePath).isDirectory()) {
            console.log('rmdir ' + filePath);
            fs.rmSync(filePath, { recursive: true });
        } else {
            console.log('rm ' + filePath);
            fs.unlinkSync(filePath);
        }
    }
}

/**
 * Main function to scan and remove psutil installations.
 */
function main() {
    const locations = [os.homedir() + '/.local/lib/node_modules']; // Approximation for user site-packages in Node context
    locations.push(os.homedir() + '/.npm'); // Common npm cache location
    
    // Get system-wide site packages if running as root or with appropriate permissions
    try {
        const sysPath = os.homedir() + '/usr/lib/node_modules';
        if (fs.existsSync(sysPath)) {
            locations.push(sysPath);
        }
    } catch (e) {
        // Ignore errors accessing system paths
    }

    for (const root of locations) {
        if (fs.existsSync(root) && fs.statSync(root).isDirectory()) {
            const items = fs.readdirSync(root);
            for (const name of items) {
                if (name.includes(PKGNAME)) {
                    const abspath = path.join(root, name);
                    rmpath(abspath);
                }
            }
        }
    }
}

main();
