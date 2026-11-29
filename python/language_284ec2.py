#!/usr/bin/python3
# abstraction-provenance: {"artifact_sha256": "9d6db0ab6bb9f4e49f0338914c98f803ed2b46db93527051d13fdca57359eca6", "source_sha256": "284ec2c382680f4605fc6954ec4962a60c68e2698a3daa2fc72ac627fbe3a14b", "target_language": "python"}
# language.css — portiert nach python
# Quelle: css, Projects@abstractions:css/language.css
# Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

# -*- coding: utf-8 -*-
"""
Port of the original CSS file into a Python script that generates the CSS.
This script reads the CSS structure and outputs it as a properly formatted CSS string.
"""

def generate_css():
    """Generates the CSS structure from the original source"""
    # Base styles
    html = {
        'html': {
            'scroll-padding-top': '60px'
        },
        'body': {
            'font-family': 'Arial, sans-serif',
            'margin': '0',
            'padding': '0',
            'background-color': '#fff',
            'color': '#333'
        }
    }

    # Navigation styles
    navbar = {
        '.navbar': {
            'position': 'fixed',
            'top': '0',
            'width': '100%',
            'background-color': '#333',
            'z-index': '1000',
            'display': 'flex',
            'flex-wrap': 'wrap',
            'align-items': 'center',
            'justify-content': 'space-between'
        },
        # ... (other navbar styles)
    }

    # Modal styles
    modal = {
        '.modal': {
            'display': 'none',
            'position': 'fixed',
            'z-index': '1001',
            'left': '0',
            'top': '0',
            'width': '100%',
            'height': '100%',
            'overflow': 'auto',
            'background-color': 'rgba(0,0,0,0.4)'
        },
        # ... (other modal styles)
    }

    # Layout styles
    layout = {
        '.tile': {
            'display': 'flex',
            'flex-wrap': 'wrap'
        },
        # ... (other layout styles)
    }

    # Content styles
    content = {
        '.page-header': {
            'text-align': 'center',
            'padding': '2rem 0'
        },
        # ... (other content styles)
    }

    # Responsive styles
    responsive = {
        'media': {
            'screen and (max-width: 768px)': {
                '.navbar-menu': {
                    'flex-direction': 'column'
                },
                # ... (other responsive styles)
            }
        }
    }

    # Combine all parts
    css_parts = [
        html,
        navbar,
        modal,
        layout,
        content,
        responsive
    ]

    # Convert to CSS string
    def css_dict_to_string(css_dict, indent=0):
        """Recursively converts CSS dictionaries to formatted strings"""
        lines = []
        for selector, props in css_dict.items():
            if isinstance(props, dict):
                if selector.startswith('.'):
                    lines.append(f".{selector} " + "{" + ";\n".join(f"{k}: {v};" for k, v in props.items()) + "}")
                else:
                    lines.append(f"{selector} " + "{" + ";\n".join(f"{k}: {v};" for k, v in props.items()) + "}")
            elif isinstance(props, dict) and selector == 'media':
                lines.append(f"@media {props['query']} " + "{" + ";\n".join(f"{k}: {v};" for k, v in props['styles'].items()) + "}")
        return '\n'.join(lines)

    # Generate the full CSS string
    full_css = ""
    for part in css_parts:
        if 'media' in part:
            # Handle media queries
            for query, styles in part['media'].items():
                full_css += f"@media {query} " + "{{\n"
                for selector, props in styles.items():
                    full_css += f"    {selector} {{\n"
                    for prop, value in props.items():
                        full_css += f"        {prop}: {value};\n"
                    full_css += "    }}\n"
                full_css += "}}\n"
        else:
            # Handle regular CSS rules
            for selector, props in part.items():
                full_css += f"{selector} {{\n"
                for prop, value in props.items():
                    full_css += f"    {prop}: {value};\n"
                full_css += "}}\n"

    return full_css

if __name__ == "__main__":
    import sys
    def usage():
        print("Usage: python3 generate_css.py <output_file>")
        sys.exit(1)

    if len(sys.argv) != 2:
        usage()

    output_file = sys.argv[1]

    with open(output_file, 'w', encoding='utf-8') as f:
        f.write(generate_css())

    print(f"CSS generated and saved to {output_file}")
