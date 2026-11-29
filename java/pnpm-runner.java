// abstraction-provenance: {"artifact_sha256": "fc6ab63bf684f26840755922c80753d82889794b529115228e2ac58d6f4dcb49", "source_sha256": "fb6ed9879b8b20f3f0ab118add3b2694d84b495df99859368659cd9fedabf0d6", "target_language": "java"}
// pnpm-runner.mjs — portiert nach java
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/pnpm-runner.mjs
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.util.Map;
import java.util.HashMap;
import java.util.Map.Entry;

public class PnpmRunner {
    public static class SpawnSpec {
        public String command;
        public String[] args;
        public Map<String, String> options;

        public SpawnSpec(String command, String[] args, Map<String, String> options) {
            this.command = command;
            this.args = args;
            this.options = options;
        }
    }

    public static class Runner {
        public String command;
        public String[] args;
        public boolean shell;
        public boolean windowsVerbatimArguments;

        public Runner(String command, String[] args, boolean shell, boolean windowsVerbatimArguments) {
            this.command = command;
            this.args = args;
            this.shell = shell;
            this.windowsVerbatimArguments = windowsVerbatimArguments;
        }
    }

    public static Runner resolvePnpmRunner(Map<String, Object> params) {
        String[] pnpmArgs = (String[]) params.get("pnpmArgs");
        String[] nodeArgs = (String[]) params.get("nodeArgs");
        String npmExecPath = (String) params.get("npmExecPath");
        String nodeExecPath = System.getProperty("java.home") + "/bin/java";
        String platform = System.getProperty("os.name");
        String comSpec = System.getProperty("com.spec");
        String buildCmdExeCommandLine = "pnpm.cmd";

        if (npmExecPath != null && npmExecPath.length() > 0 && isPnpmExecPath(npmExecPath)) {
            return new Runner(nodeExecPath, combineArgs(nodeArgs, npmExecPath, pnpmArgs), false, false);
        }

        if (platform.equals("Windows 10") || platform.equals("Windows 11")) {
            return new Runner(comSpec, combineArgs(new String[] {"pnpm.cmd"}, buildCmdExeCommandLine, pnpmArgs), false, true);
        }

        return new Runner("pnpm", pnpmArgs, false, false);
    }

    public static SpawnSpec createPnpmRunnerSpawnSpec(Map<String, Object> params) {
        Runner runner = resolvePnpmRunner(params);
        return new SpawnSpec(runner.command, runner.args, new HashMap<>());
    }

    public static Process spawnPnpmRunner(Map<String, Object> params) throws IOException {
        SpawnSpec spawnSpec = createPnpmRunnerSpawnSpec(params);
        return Runtime.getRuntime().exec(spawnSpec.command, spawnSpec.args, null);
    }

    public static boolean isPnpmExecPath(String value) {
        return value.toLowerCase().endsWith(".exe") || value.toLowerCase().endsWith(".cmd");
    }

    public static String[] combineArgs(String[] nodeArgs, String npmExecPath, String[] pnpmArgs) {
        String[] args = new String[nodeArgs.length + pnpmArgs.length + 1];
        System.arraycopy(nodeArgs, 0, args, 0, nodeArgs.length);
        args[args.length - 1] = npmExecPath;
        System.arraycopy(pnpmArgs, 0, args, args.length - pnpmArgs.length, pnpmArgs.length);
        return args;
    }

    public static void main(String[] args) throws IOException {
        Map<String, Object> params = new HashMap<>();
        params.put("pnpmArgs", new String[] {"arg1", "arg2"});
        params.put("nodeArgs", new String[] {"arg3", "arg4"});
        params.put("npmExecPath", "/usr/bin/pnpm");
        params.put("nodeExecPath", "/usr/bin/java");
        params.put("platform", "Linux");
        params.put("comSpec", "/c/Windows/System32/cmd.exe");

        Runner runner = resolvePnpmRunner(params);
        System.out.println("Command: " + runner.command);
        System.out.println("Args: " + java.util.Arrays.toString(runner.args));
        System.out.println("Shell: " + runner.shell);
        System.out.println("Windows Verbatim Arguments: " + runner.windowsVerbatimArguments);

        SpawnSpec spawnSpec = createPnpmRunnerSpawnSpec(params);
        Process process = spawnPnpmRunner(params);
        System.out.println("Process ID: " + process.pid());
    }
}
