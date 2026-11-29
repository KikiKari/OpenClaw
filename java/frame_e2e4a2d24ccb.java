// abstraction-provenance: {"artifact_sha256": "cd7f640e672a6169c4e8987549e877e9afb69d75b315a34fe206939c8a5e9d09", "source_sha256": "b339455e9e618c836ccf2e3732e4fec9897f079730d8814eadb716e2459df453", "target_language": "java"}
// frame.sh — portiert nach java
// Quelle: shell, OpenClaw@gateway1:skills/video-frames/scripts/frame.sh
// auch in: OpenClaw@gateway2:skills/video-frames/scripts/frame.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.nio.file.*;
import java.util.*;

public class Frame {
    
    private static void usage() {
        System.err.println("Usage:");
        System.err.println("  frame.sh <video-file> [--time HH:MM:SS] [--index N] --out /path/to/frame.jpg");
        System.err.println();
        System.err.println("Examples:");
        System.err.println("  frame.sh video.mp4 --out /tmp/frame.jpg");
        System.err.println("  frame.sh video.mp4 --time 00:00:10 --out /tmp/frame-10s.jpg");
        System.err.println("  frame.sh video.mp4 --index 0 --out /tmp/frame0.png");
        System.exit(2);
    }
    
    public static void main(String[] args) {
        if (args.length == 0 || args[0].equals("-h") || args[0].equals("--help")) {
            usage();
        }
        
        String in = args[0];
        List<String> remainingArgs = Arrays.asList(args).subList(1, args.length);
        
        String time = "";
        String index = "";
        String out = "";
        
        Iterator<String> it = remainingArgs.iterator();
        while (it.hasNext()) {
            String arg = it.next();
            switch (arg) {
                case "--time":
                    if (!it.hasNext()) {
                        System.err.println("Missing value for --time");
                        usage();
                    }
                    time = it.next();
                    break;
                case "--index":
                    if (!it.hasNext()) {
                        System.err.println("Missing value for --index");
                        usage();
                    }
                    index = it.next();
                    break;
                case "--out":
                    if (!it.hasNext()) {
                        System.err.println("Missing value for --out");
                        usage();
                    }
                    out = it.next();
                    break;
                default:
                    System.err.println("Unknown arg: " + arg);
                    usage();
            }
        }
        
        File inFile = new File(in);
        if (!inFile.exists()) {
            System.err.println("File not found: " + in);
            System.exit(1);
        }
        
        if (out.isEmpty()) {
            System.err.println("Missing --out");
            usage();
        }
        
        // Create output directory
        try {
            Path outPath = Paths.get(out);
            Path parentDir = outPath.getParent();
            if (parentDir != null) {
                Files.createDirectories(parentDir);
            }
        } catch (IOException e) {
            System.err.println("Failed to create output directory: " + e.getMessage());
            System.exit(1);
        }
        
        try {
            ProcessBuilder pb;
            if (!index.isEmpty()) {
                pb = new ProcessBuilder(
                    "ffmpeg", "-hide_banner", "-loglevel", "error", "-y",
                    "-i", in,
                    "-vf", "select=eq(n\\," + index + ")",
                    "-vframes", "1",
                    out
                );
            } else if (!time.isEmpty()) {
                pb = new ProcessBuilder(
                    "ffmpeg", "-hide_banner", "-loglevel", "error", "-y",
                    "-ss", time,
                    "-i", in,
                    "-frames:v", "1",
                    out
                );
            } else {
                pb = new ProcessBuilder(
                    "ffmpeg", "-hide_banner", "-loglevel", "error", "-y",
                    "-i", in,
                    "-vf", "select=eq(n\\,0)",
                    "-vframes", "1",
                    out
                );
            }
            
            Process process = pb.start();
            int exitCode = process.waitFor();
            
            if (exitCode != 0) {
                // Read error stream to get ffmpeg error messages
                BufferedReader reader = new BufferedReader(new InputStreamReader(process.getErrorStream()));
                String line;
                while ((line = reader.readLine()) != null) {
                    System.err.println(line);
                }
                System.exit(exitCode);
            }
            
            System.out.println(out);
            
        } catch (IOException | InterruptedException e) {
            System.err.println("Error executing ffmpeg: " + e.getMessage());
            System.exit(1);
        }
    }
}
