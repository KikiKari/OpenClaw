# abstraction-provenance: {"artifact_sha256": "0449c6f5fcf4960e11ad2386caf1d2f0d6dcc8c188e67131a17b66f7fa467b03", "source_sha256": "d91713a900200e3773a7b2c425144709a475cdd54c2f600ae9e5b91cc6ada258", "target_language": "powershell"}
# padding.py — portiert nach powershell
# Quelle: python, Manager: padding.py
# Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

# powershell/padding.ps1

```powershell
<#
.SYNOPSIS
    Demonstrates the equivalent of Python's rich.padding.Padding with expand=False.

.DESCRIPTION
    PowerShell 7 does not have a built-in equivalent of Python's rich.padding.Padding.
    The behavior is reproduced with the native PowerShell string padding operators.

    In Python:
        Padding("Hello", (2, 4), style="on blue", expand=False)
    produces the string "  Hello  " (2 spaces on the left, 4 on the right),
    because expand=False means the padding is not distributed across the line.

    In PowerShell:
        "  Hello" + "    "
    produces the same result.

.EXAMPLE
    .\padding.ps1
#>

# The Python "style" parameter is a rich console style. PowerShell has no equivalent,
# so it is not carried over. The padding itself is the important part.

$leftPadding = 2
$rightPadding = 4

$test = "Hello"
$test = " " * $leftPadding + $test + " " * $rightPadding

$test
```
