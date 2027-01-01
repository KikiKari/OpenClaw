// abstraction-provenance: {"artifact_sha256": "4fb7a243b34d39e5844cdd7ac183735086b663bbd0460e70e956fd03765c71a3", "source_sha256": "d98778a027f2c2941bd267f4559b018f2bc745d7899d716557a18afa79e609a4", "target_language": "java"}
// check_language_tools.py — portiert nach java
// Quelle: python, Manager: check_language_tools.py
// Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

public class Main {
    public static void main(String[] args) throws Exception {
        java.util.Map<String, String[]> cases = new java.util.HashMap<>();
        cases.put("javascript", new String[]{"node", "--check"});
        cases.put("perl5", new String[]{"perl", "-c"});
        cases.put("python", new String[]{"python3", "-m", "py_compile"});
        cases.put("shell", new String[]{"bash", "-n"});
        cases.put("perl6", new String[]{"raku", "-c"});
        cases.put("ruby", new String[]{"ruby", "-c"});
        cases.put("lua", new String[]{"luac", "-p"});
        cases.put("go", new String[]{"gofmt", "-e"});

        java.io.File tempDir = java.io.File.createTempFile("check_language_tools", ".tmp").getAbsoluteFile();
        tempDir.deleteOnExit();

        for (java.util.Map.Entry<String, String[]> entry : cases.entrySet()) {
            String name = entry.getKey();
            String[] command = entry.getValue();
            String code = "console.log(1);\n";
            if ("perl5".equals(name)) code = "use strict;\nprint 1;\n";
            else if ("python".equals(name)) code = "print(1)\n";
            else if ("shell".equals(name)) code = "echo 1\n";
            else if ("perl6".equals(name)) code = "say 1;\n";
            else if ("ruby".equals(name)) code = "puts 1\n";
            else if ("lua".equals(name)) code = "print(1)\n";
            else if ("go".equals(name)) code = "package main\nfunc main() {}\n";

            java.io.File file = new java.io.File(tempDir, name);
            java.io.FileWriter writer = new java.io.FileWriter(file);
            writer.write(code);
            writer.close();

            ProcessBuilder pb = new ProcessBuilder(command[0], command.length > 1 ? command[1] : "", file.getAbsolutePath());
            pb.redirectErrorStream(true);
            Process p = pb.start();
            int returnCode = p.waitFor();

            System.out.println(name + " ok");
            if (returnCode != 0) {
                java.io.BufferedReader reader = new java.io.BufferedReader(new java.io.InputStreamReader(p.getErrorStream()));
                StringBuilder stderr = new StringBuilder();
                String line;
                while ((line = reader.readLine()) != null) {
                    stderr.append(line);
                }
                System.out.println("FAILED: " + stderr.toString().substring(0, Math.min(stderr.length(), 200)));
                throw new java.lang.SystemExitException(1);
            }
        }

        String testPwshCode = "Write-Output 1\n";
        java.io.File testFile = new java.io.File(tempDir, "test.ps1");
        java.io.FileWriter testWriter = new java.io.FileWriter(testFile);
        testWriter.write(testPwshCode);
        testWriter.close();

        ProcessBuilder pwshBuilder = new ProcessBuilder("pwsh", "-NoProfile", "-Command", "$null = [ScriptBlock]::Create((Get-Content -Raw '" + testFile.getAbsolutePath() + "'))");
        pwshBuilder.redirectErrorStream(true);
        Process pwshProcess = pwshBuilder.start();
        int pwshReturnCode = pwshProcess.waitFor();

        System.out.println("powershell ok");
        if (pwshReturnCode != 0) {
            throw new java.lang.SystemExitException(1);
        }

        ProcessBuilder tclBuilder = new ProcessBuilder("tclsh", "/dev/stdin");
        tclBuilder.redirectErrorStream(true);
        Process tclProcess = tclBuilder.start();
        int tclReturnCode = tclProcess.waitFor();

        System.out.println("tcl ok");
        if (tclReturnCode != 0) {
            throw new java.lang.SystemExitException(1);
        }
    }
}
