#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "863af2d47b8e969c637369aebf120c914788d20e5981e96b0a608ffa824543ab", "source_sha256": "f406460bc73980118d8d15186daa51918d52752562641e27d19eb453c0c0817e", "target_language": "javascript"}
// style.css — portiert nach javascript
// Quelle: css, Manager: style.css
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

/**
 * Generates the CSS content defined in 'style.css' and writes it to a file.
 * This script reconstructs the exact structure and content of the original CSS file
 * using JavaScript string construction, rather than embedding a raw string literal.
 */

const fs = require('fs');
const path = require('path');

/**
 * Represents a CSS rule block.
 */
class CssRule {
  constructor(selector, properties) {
    this.selector = selector;
    this.properties = properties;
  }

  /**
   * Generates the CSS string for this rule.
   */
  generate() {
    const propertyStrings = this.properties.map(prop => {
      const [key, value] = prop;
      return `${key}: ${value};`;
    });

    return `${this.selector} {\n  ${propertyStrings.join('\n  ')}\n}`;
  }
}

/**
 * Represents a CSS comment block.
 */
class CssComment {
  constructor(content) {
    this.content = content;
  }

  /**
   * Generates the CSS string for this comment.
   */
  generate() {
    return `/*\n${this.content}\n*/`;
  }
}

/**
 * Represents a standalone line of text (like the header or footer).
 */
class CssTextLine {
  constructor(content) {
    this.content = content;
  }

  /**
   * Generates the CSS string for this line.
   */
  generate() {
    return this.content;
  }
}

/**
 * Main generator class that builds the full CSS document structure.
 */
class CssDocumentGenerator {
  constructor() {
    // Header: Copyright and License text
    const headerLines = [
      '/*',
      '                            __  __            _',
      '                         ___\\ \\/ /_ __   __ _| |_ ',
      '                        / _ \\ \\/ | \'_ \\/ _` | __|',
      '                       |  __//  \\| |_) | (_| | |_ ',
      '                        \\\\___/_/\\\\_ .__/ \\\\__,_|\\\\__|',
      '                                 |_| XML parser',
      '',
      '   Copyright (c) 2000      Clark Cooper <coopercc@users.sourceforge.net>',
      '   Copyright (c) 2000-2004 Fred L. Drake, Jr. <fdrake@users.sourceforge.net>',
      '   Copyright (c) 2021      Sebastian Pipping <sebastian@pipping.org>',
      '   Licensed under the MIT license:',
      '',
      '   Permission is  hereby granted,  free of charge,  to any  person obtaining',
      '   a  copy  of  this  software   and  associated  documentation  files  (the',
      '   "Software"),  to  deal in  the  Software  without restriction,  including',
      '   without  limitation the  rights  to use,  copy,  modify, merge,  publish,',
      '   distribute, sublicense, and/or sell copies of the Software, and to permit',
      '   persons  to whom  the Software  is  furnished  to  do so,  subject  to  the',
      '   following conditions:',
      '',
      '   The above copyright  notice and this permission notice  shall be included',
      '   in all copies or substantial portions of the Software.',
      '',
      '   THE  SOFTWARE  IS  PROVIDED  "AS  IS",  WITHOUT  WARRANTY  OF  ANY  KIND,',
      '   EXPRESS  OR IMPLIED,  INCLUDING  BUT  NOT LIMITED  TO  THE WARRANTIES  OF',
      '   MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN',
      '   NO EVENT SHALL THE AUTHORS OR  COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM,',
      '   DAMAGES OR  OTHER LIABILITY, WHETHER  IN AN  ACTION OF CONTRACT,  TORT OR',
      '   OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE',
      '   USE OR OTHER DEALINGS IN THE SOFTWARE.',
      '*/',
      '',
      '/* Stop not using half the screen */',
      ''
    ];

    // Rules: body and .cpp-symbols dt
    const rules = [
      new CssRule('body', [
        ['max-width', 'none'] // /* was: 80ch */
      ]),
      '',
      new CssRule('.cpp-symbols dt', [
        ['font-family', 'monospace']
      ])
    ];

    // Footer comment
    const footerComment = new CssComment(
      '/* Resemble style of <footer> which is not part of xhtml1-strict */' +
      '\n\n' +
      '.footer {' +
      '\n  font-size: var(--ok-fs-5);' +
      '\n  color: var(--ok-tc-1);' +
      '\n}'
    );

    // Assemble the full content
    const lines = [...headerLines, ...rules, footerComment];
    
    // Join with newlines and ensure trailing newline if needed for file integrity
    this.content = lines.join('\n');
  }

  /**
   * Generates the final CSS string.
   */
  generateCss() {
    return this.content;
  }

  /**
   * Writes the generated CSS to a file.
   * @param {string} outputPath - The path to the output file.
   */
  writeToFile(outputPath) {
    const cssContent = this.generateCss();
    fs.writeFileSync(outputPath, cssContent, 'utf8');
    console.log(`CSS successfully written to: ${outputPath}`);
  }
}

// Entry point logic
const outputPath = process.argv[2];

if (!outputPath) {
  console.error('Usage: node script.js <output-file>');
  process.exit(1);
}

const generator = new CssDocumentGenerator();
generator.writeToFile(outputPath);
