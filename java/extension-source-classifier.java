// abstraction-provenance: {"artifact_sha256": "dc5450f9d7414ccdf3c5bba35a8b155368ee2a9a518a6225ac5a5d8886559985", "source_sha256": "13d5446c5e30146c4173cad6e5ecff0482c7febec4cd8586ae04dff1eaf2417b", "target_language": "java"}
// extension-source-classifier.mjs — portiert nach java
// Quelle: javascript, Manager: extension-source-classifier.mjs
// Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

import java.util.regex.Pattern;

public class ExtensionSourceClassifier {

    private static final Pattern CODE_FILE_RE = Pattern.compile("\\.(?:[cm]?ts|[cm]?js|tsx|jsx)$", Pattern.CASE_INSENSITIVE);
    private static final Pattern DECLARATION_FILE_RE = Pattern.compile("\\.d\\.ts$", Pattern.CASE_INSENSITIVE);
    private static final Pattern RUNTIME_API_BARREL_RE = Pattern.compile("(^|/)runtime-api\\.(?:[cm]?ts|[cm]?js|tsx|jsx)$", Pattern.CASE_INSENSITIVE);
    private static final Pattern PUBLIC_API_BARREL_RE = Pattern.compile("(^|/)api\\.(?:[cm]?ts|[cm]?js|tsx|jsx)$", Pattern.CASE_INSENSITIVE);
    private static final Pattern TEST_LIKE_SEGMENT_RE = Pattern.compile("(^|/)(?:__tests__|fixtures|test|tests|test-fixtures|test-support|test-utils)(?:/|$)", Pattern.CASE_INSENSITIVE);
    private static final Pattern TEST_LIKE_FILENAME_RE = Pattern.compile("(^/)[^/]*test-(?:support|helpers|fixtures|harness)\\.(?:[cm]?ts|[cm]?js|tsx|jsx)$", Pattern.CASE_INSENSITIVE);
    private static final Pattern TEST_SHARED_FILENAME_RE = Pattern.compile("(^/)[^/]*\\.test-[^/]*\\.(?:[cm]?ts|[cm]?js|tsx|jsx)$", Pattern.CASE_INSENSITIVE);
    private static final Pattern TEST_CANARY_FILENAME_RE = Pattern.compile("(^/)\\__rootdir_boundary_canary__\\.(?:[cm]?ts|[cm]?js|tsx|jsx)$", Pattern.CASE_INSENSITIVE);
    private static final Pattern SNAPSHOT_FILE_RE = Pattern.compile("\\.snap$", Pattern.CASE_INSENSITIVE);
    private static final Pattern SUFFIX_SKIP_RE = Pattern.compile("\\.(?:test|spec|fixture)\\.", Pattern.CASE_INSENSITIVE);
    private static final Pattern INFRA_DIR_RE = Pattern.compile("(^|/)(?:coverage|dist|node_modules)(?:/|$)", Pattern.CASE_INSENSITIVE);
    private static final Pattern INFRA_NAME_RE = Pattern.compile("(test-harness|test-support|test-helpers|test-fixtures)", Pattern.CASE_INSENSITIVE);

    public static class ClassificationResult {
        public final String normalizedPath;
        public final boolean isCodeFile;
        public final boolean isRuntimeApiBarrel;
        public final boolean isPublicApiBarrel;
        public final boolean isTestLike;
        public final boolean isInfraArtifact;
        public final boolean isProductionSource;

        public ClassificationResult(String normalizedPath, boolean isCodeFile, boolean isRuntimeApiBarrel, boolean isPublicApiBarrel, boolean isTestLike, boolean isInfraArtifact, boolean isProductionSource) {
            this.normalizedPath = normalizedPath;
            this.isCodeFile = isCodeFile;
            this.isRuntimeApiBarrel = isRuntimeApiBarrel;
            this.isPublicApiBarrel = isPublicApiBarrel;
            this.isTestLike = isTestLike;
            this.isInfraArtifact = isInfraArtifact;
            this.isProductionSource = isProductionSource;
        }
    }

    public static String normalizeExtensionSourcePath(String filePath) {
        return filePath.replace("\\", "/");
    }

    public static ClassificationResult classifyBundledExtensionSourcePath(String filePath) {
        String normalizedPath = normalizeExtensionSourcePath(filePath);

        boolean isCodeFile = CODE_FILE_RE.matcher(normalizedPath).matches() && !DECLARATION_FILE_RE.matcher(normalizedPath).matches();
        boolean isRuntimeApiBarrel = RUNTIME_API_BARREL_RE.matcher(normalizedPath).matches();
        boolean isPublicApiBarrel = PUBLIC_API_BARREL_RE.matcher(normalizedPath).matches();
        boolean isTestLike =
                TEST_LIKE_SEGMENT_RE.matcher(normalizedPath).matches() ||
                TEST_LIKE_FILENAME_RE.matcher(normalizedPath).matches() ||
                TEST_SHARED_FILENAME_RE.matcher(normalizedPath).matches() ||
                TEST_CANARY_FILENAME_RE.matcher(normalizedPath).matches() ||
                SUFFIX_SKIP_RE.matcher(normalizedPath).matches() ||
                SNAPSHOT_FILE_RE.matcher(normalizedPath).matches() ||
                INFRA_NAME_RE.matcher(normalizedPath).matches();
        boolean isInfraArtifact = INFRA_DIR_RE.matcher(normalizedPath).matches();

        boolean isProductionSource = isCodeFile && !isRuntimeApiBarrel && !isTestLike && !isInfraArtifact;

        return new ClassificationResult(normalizedPath, isCodeFile, isRuntimeApiBarrel, isPublicApiBarrel, isTestLike, isInfraArtifact, isProductionSource);
    }
}
