// abstraction-provenance: {"artifact_sha256": "14c649ef7a514d79246430a935993018e5001e20e4a02b7967cf3278276c26ce", "source_sha256": "fe5bd428e28324f46c3f6b345824cb635fe509b1beb72e9d75d41d955b52eb48", "target_language": "javascript"}
// html.py — portiert nach javascript
// Quelle: python, Manager: html.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

'use strict';
Object.defineProperty(exports, '__esModule', { value: true });

const { escape } = require('node:html');
const { createWriteStream } = require('node:io');

const { Version } = require('incremental');

const log = require('twisted/python/log').log;
const deprecated = require('twisted/python/deprecate').deprecated;

/**
 * I hold HTML generation helpers.
 */

/**
 * @deprecated since 15.3.0, use "twisted.web.template" instead
 */
function PRE(text) {
    return '<pre>' + escape(text) + '</pre>';
}

/**
 * @deprecated since 15.3.0, use "twisted.web.template" instead
 */
function UL(lst) {
    const io = createWriteStream();
    io.write('<ul>\n');
    for (const el of lst) {
        io.write(`<li> ${el}</li>\n`);
    }
    io.write('</ul>');
    return io.toString();
}

/**
 * @deprecated since 15.3.0, use "twisted.web.template" instead
 */
function linkList(lst) {
    const io = createWriteStream();
    io.write('<ul>\n');
    for (const [hr, el] of lst) {
        io.write(`<li> <a href="${hr}">${el}</a></li>\n`);
    }
    io.write('</ul>');
    return io.toString();
}

/**
 * @deprecated since 15.3.0, use "twisted.web.template" instead
 */
function output(func, ...args) {
    const kw = arguments.length > 2 ? Object.fromEntries(
        Array.from({ length: arguments.length - 2 }, (_, i) => [i, arguments[i + 2]])
    ) : {};
    try {
        return func(...args, kw);
    } catch (err) {
        log.msg(`Error calling ${func}:`);
        log.err(err);
        return PRE('An error occurred.');
    }
}

exports.PRE = PRE;
exports.UL = UL;
exports.linkList = linkList;
exports.output = output;
