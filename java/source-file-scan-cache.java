// abstraction-provenance: {"artifact_sha256": "45458c9ec2f1b24b61f67c1cf418a69a318274855e56557214213acda09c9497", "source_sha256": "44f04cb59342c4d1b0965cd87195e903f79fc80231b0f537dba10313bc29aa00", "target_language": "java"}
// source-file-scan-cache.mjs — portiert nach java
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/lib/source-file-scan-cache.mjs
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.DirectoryStream;
import java.nio.file.Files;
import java.nio.file.LinkOption;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.nio.file.attribute.BasicFileAttributes;
import java.util.ArrayList;
import java.util.Collections;
import java.util.Comparator;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.CompletionException;

public final class SourceFileScanCache {
    private static final Map<CacheKey, CompletableFuture<List<SourceFileContent>>> SCAN_CACHE =
            new HashMap<>();

    private SourceFileScanCache() {
    }

    public static final class Params {
        public final String repoRoot;
        public final List<String> scanRoots;
        public final Set<String> scanExtensions;
        public final Set<String> ignoredDirNames;

        public Params(
                String repoRoot,
                List<String> scanRoots,
                Set<String> scanExtensions,
                Set<String> ignoredDirNames) {
            this.repoRoot = Objects.requireNonNull(repoRoot, "repoRoot");
            this.scanRoots = Collections.unmodifiableList(new ArrayList<>(
                    Objects.requireNonNull(scanRoots, "scanRoots")));
            this.scanExtensions = Collections.unmodifiableSet(new HashSet<>(
                    Objects.requireNonNull(scanExtensions, "scanExtensions")));
            this.ignoredDirNames = Collections.unmodifiableSet(new HashSet<>(
                    Objects.requireNonNull(ignoredDirNames, "ignoredDirNames")));
        }
    }

    public static final class SourceFileContent {
        public final String filePath;
        public final String relativeFile;
        public final String content;

        public SourceFileContent(String filePath, String relativeFile, String content) {
            this.filePath = filePath;
            this.relativeFile = relativeFile;
            this.content = content;
        }
    }

    private static final class CacheKey {
        private final String repoRoot;
        private final List<String> scanRoots;
        private final List<String> scanExtensions;
        private final List<String> ignoredDirNames;

        private CacheKey(Params params) {
            this.repoRoot = params.repoRoot;
            this.scanRoots = new ArrayList<>(params.scanRoots);
            this.scanExtensions = new ArrayList<>(params.scanExtensions);
            this.ignoredDirNames = new ArrayList<>(params.ignoredDirNames);
            Collections.sort(this.scanExtensions);
            Collections.sort(this.ignoredDirNames);
        }

        @Override
        public boolean equals(Object other) {
            if (this == other) {
                return true;
            }
            if (!(other instanceof CacheKey)) {
                return false;
            }
            CacheKey that = (CacheKey) other;
            return repoRoot.equals(that.repoRoot)
                    && scanRoots.equals(that.scanRoots)
                    && scanExtensions.equals(that.scanExtensions)
                    && ignoredDirNames.equals(that.ignoredDirNames);
        }

        @Override
        public int hashCode() {
            return Objects.hash(repoRoot, scanRoots, scanExtensions, ignoredDirNames);
        }
    }

    public static CompletableFuture<List<SourceFileContent>> collectSourceFileContents(Params params) {
        Objects.requireNonNull(params, "params");
        CacheKey key = new CacheKey(params);
        CompletableFuture<List<SourceFileContent>> result;

        synchronized (SCAN_CACHE) {
            result = SCAN_CACHE.get(key);
            if (result != null) {
                return result;
            }
            result = new CompletableFuture<>();
            SCAN_CACHE.put(key, result);
        }

        final CompletableFuture<List<SourceFileContent>> cachedResult = result;
        try {
            CompletableFuture.supplyAsync(() -> loadSourceFiles(params))
                    .whenComplete((contents, error) -> {
                        if (error == null) {
                            cachedResult.complete(contents);
                        } else {
                            synchronized (SCAN_CACHE) {
                                if (SCAN_CACHE.get(key) == cachedResult) {
                                    SCAN_CACHE.remove(key);
                                }
                            }
                            cachedResult.completeExceptionally(error);
                        }
                    });
        } catch (Throwable error) {
            synchronized (SCAN_CACHE) {
                if (SCAN_CACHE.get(key) == cachedResult) {
                    SCAN_CACHE.remove(key);
                }
            }
            cachedResult.completeExceptionally(error);
        }

        return result;
    }

    private static List<SourceFileContent> loadSourceFiles(Params params) {
        try {
            Path repoRoot = Paths.get(params.repoRoot);
            List<CompletableFuture<List<Path>>> rootScans = new ArrayList<>();

            for (String root : params.scanRoots) {
                Path rootPath = joinLikeNode(repoRoot, Paths.get(root));
                rootScans.add(CompletableFuture.supplyAsync(
                        () -> walkFiles(params, rootPath)));
            }

            CompletableFuture.allOf(rootScans.toArray(new CompletableFuture<?>[0])).join();

            List<Path> files = new ArrayList<>();
            for (CompletableFuture<List<Path>> rootScan : rootScans) {
                files.addAll(rootScan.join());
            }
            files.sort(Comparator.comparing(file -> normalizeRepoPath(repoRoot, file)));

            List<CompletableFuture<SourceFileContent>> reads = new ArrayList<>();
            for (Path file : files) {
                reads.add(CompletableFuture.supplyAsync(() -> {
                    try {
                        String filePath = file.toString();
                        return new SourceFileContent(
                                filePath,
                                normalizeRepoPath(repoRoot, file),
                                new String(Files.readAllBytes(file), StandardCharsets.UTF_8));
                    } catch (IOException error) {
                        throw new CompletionException(error);
                    }
                }));
            }

            CompletableFuture.allOf(reads.toArray(new CompletableFuture<?>[0])).join();
            List<SourceFileContent> contents = new ArrayList<>(reads.size());
            for (CompletableFuture<SourceFileContent> read : reads) {
                contents.add(read.join());
            }
            return contents;
        } catch (CompletionException error) {
            throw error;
        } catch (RuntimeException error) {
            throw error;
        }
    }

    private static Path joinLikeNode(Path base, Path child) {
        Path relativeChild = child.isAbsolute() ? child.getRoot().relativize(child) : child;
        return base.resolve(relativeChild).normalize();
    }

    private static List<Path> walkFiles(Params params, Path rootDir) {
        List<Path> out = new ArrayList<>();
        List<Path> entries = new ArrayList<>();

        try (DirectoryStream<Path> stream = Files.newDirectoryStream(rootDir)) {
            for (Path entry : stream) {
                entries.add(entry);
            }
        } catch (IOException error) {
            if (error instanceof java.nio.file.NoSuchFileException) {
                return out;
            }
            throw new CompletionException(error);
        }

        entries.sort(Comparator.comparing(path -> path.getFileName().toString()));

        for (Path entryPath : entries) {
            String name = entryPath.getFileName().toString();
            try {
                BasicFileAttributes attributes = Files.readAttributes(
                        entryPath, BasicFileAttributes.class, LinkOption.NOFOLLOW_LINKS);
                if (attributes.isDirectory()) {
                    if (!params.ignoredDirNames.contains(name)) {
                        out.addAll(walkFiles(params, entryPath));
                    }
                } else if (attributes.isRegularFile()
                        && params.scanExtensions.contains(extensionName(name))) {
                    out.add(entryPath);
                }
            } catch (IOException error) {
                throw new CompletionException(error);
            }
        }

        return out;
    }

    private static String extensionName(String fileName) {
        int dot = fileName.lastIndexOf('.');
        if (dot <= 0) {
            return "";
        }
        return fileName.substring(dot);
    }

    private static String normalizeRepoPath(Path repoRoot, Path filePath) {
        Path absoluteRoot = repoRoot.toAbsolutePath().normalize();
        Path absoluteFile = filePath.toAbsolutePath().normalize();
        return absoluteRoot.relativize(absoluteFile).toString().replace('\\', '/');
    }
}
