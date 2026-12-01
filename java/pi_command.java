// abstraction-provenance: {"artifact_sha256": "12aa5aab803c2de239c37d8769777159b2cee81ae495a2283e5e62a5ff075907", "source_sha256": "ffeefa4ab4488135ad615b1dd416d3b5b02ee3adba3a07742169cf6b6617c943", "target_language": "java"}
// pi_command.go — portiert nach java
// Quelle: go, workspace@local:skills/github-clones/openclaw/scripts/docs-i18n/pi_command.go
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

public class PiCommand {
    public static final String ENV_DOCS_PI_EXECUTABLE = "OPENCLAW_DOCS_I18N_PI_EXECUTABLE";
    public static final String ENV_DOCS_PI_ARGS = "OPENCLAW_DOCS_I18N_PI_ARGS";
    public static final String ENV_DOCS_PI_PACKAGE_VERSION = "OPENCLAW_DOCS_I18N_PI_PACKAGE_VERSION";
    public static final String ENV_DOCS_PI_OMIT_PROVIDER = "OPENCLAW_DOCS_I18N_PI_OMIT_PROVIDER";
    public static final String DEFAULT_PI_PACKAGE_VERSION = "0.58.3";

    private static final Object MATERIALIZED_PI_RUNTIME_LOCK = new Object();
    private static DocsPiCommand materializedPiRuntimeCommand = new DocsPiCommand();
    private static Throwable materializedPiRuntimeErr;

    public static DocsPiCommand resolveDocsPiCommand() {
        String executable = System.getenv(ENV_DOCS_PI_EXECUTABLE);
        if (executable != null && !executable.trim().isEmpty()) {
            return new DocsPiCommand(executable, Arrays.stream(System.getenv(ENV_DOCS_PI_ARGS).split("\\s+")).toArray(String[]::new));
        }

        try {
            String piPath = ProcessBuilder.command("which", "pi").start().getInputStream().readAllBytes().toString();
            if (piPath != null && !piPath.trim().isEmpty() && !shouldMaterializePiRuntime(piPath)) {
                return new DocsPiCommand(piPath);
            }
        } catch (Exception e) {
            // Ignore and proceed to materialize
        }

        return ensureMaterializedPiRuntime();
    }

    private static boolean shouldMaterializePiRuntime(String piPath) {
        try {
            String realPath = piPath;
            if (realPath != null) {
                realPath = Files.readSymbolicLink(piPath);
            }
            return realPath != null && realPath.contains("/Projects/pi-mono/");
        } catch (Exception e) {
            return piPath != null && piPath.contains("/Projects/pi-mono/");
        }
    }

    private static DocsPiCommand ensureMaterializedPiRuntime() {
        synchronized (MATERIALIZED_PI_RUNTIME_LOCK) {
            if (materializedPiRuntimeErr == null && !materializedPiRuntimeCommand.getExecutable().isEmpty()) {
                return materializedPiRuntimeCommand;
            }

            try {
                String runtimeDir = getMaterializedPiRuntimeDir();
                File cliPath = new File(runtimeDir, "node_modules/@mariozechner/pi-coding-agent/dist/cli.js");
                if (!cliPath.exists()) {
                    long startTime = System.currentTimeMillis();
                    Process install = new ProcessBuilder("npm", "install", "--silent", "--no-audit", "--no-fund", "@mariozechner/pi-coding-agent@" + getMaterializedPiPackageVersion())
                            .directory(new File(runtimeDir))
                            .redirectErrorStream(true)
                            .start();
                    
                    if (install.waitFor() != 0) {
                        materializedPiRuntimeErr = new RuntimeException("Failed to materialize Pi runtime: " + new String(install.getInputStream().readAllBytes()));
                        return new DocsPiCommand();
                    }
                    
                    if (System.currentTimeMillis() - startTime > 120000) {
                        materializedPiRuntimeErr = new RuntimeException("Timeout materializing Pi runtime");
                        return new DocsPiCommand();
                    }
                }
            } catch (Exception e) {
                materializedPiRuntimeErr = e;
                return new DocsPiCommand();
            }

            materializedPiRuntimeCommand = new DocsPiCommand("node", new String[]{new File(getMaterializedPiRuntimeDir(), "node_modules/@mariozechner/pi-coding-agent/dist/cli.js").getAbsolutePath()});
            materializedPiRuntimeErr = null;
            return materializedPiRuntimeCommand;
        }
    }

    private static String getMaterializedPiRuntimeDir() {
        String cacheDir = System.getProperty("user.home");
        if (cacheDir == null) {
            cacheDir = System.getProperty("java.io.tmpdir");
        }
        return new File(cacheDir, "openclaw/docs-i18n/pi-runtime/" + getMaterializedPiPackageVersion()).getAbsolutePath();
    }

    private static String getMaterializedPiPackageVersion() {
        String version = System.getenv(ENV_DOCS_PI_PACKAGE_VERSION);
        return version != null && !version.trim().isEmpty() ? version.trim() : DEFAULT_PI_PACKAGE_VERSION;
    }

    public static boolean docsPiOmitProvider() {
        String value = System.getenv(ENV_DOCS_PI_OMIT_PROVIDER);
        return value != null && (value.trim().toLowerCase().equals("1") || value.trim().toLowerCase().equals("true") || value.trim().toLowerCase().equals("yes") || value.trim().toLowerCase().equals("on"));
    }

    public static class DocsPiCommand {
        private String executable;
        private String[] args;

        public DocsPiCommand() {
            this.executable = "";
            this.args = new String[0];
        }

        public DocsPiCommand(String executable, String[] args) {
            this.executable = executable;
            this.args = args;
        }

        public String getExecutable() {
            return executable;
        }

        public String[] getArgs() {
            return args;
        }
    }
}
