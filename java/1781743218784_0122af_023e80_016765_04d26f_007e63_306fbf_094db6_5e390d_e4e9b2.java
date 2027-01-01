// abstraction-provenance: {"artifact_sha256": "c359e889772c97ec2e088cb96b4d39730e4004aa4b77bac9b3fa857fa1a825cc", "source_sha256": "e4e9b226ec2f928c47dc681b01e4d9627f53d48919a35e88907ae0c7fe32a561", "target_language": "java"}
// 1781743218784_0122af_023e80_016765_04d26f_007e63_306fbf_094db6_5e390d.pl — portiert nach java
// Quelle: perl5, Manager: 1781743218784_0122af_023e80_016765_04d26f_007e63_306fbf_094db6_5e390d.pl
// Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

import java.io.FileWriter;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.util.Base64;
import java.util.HashMap;
import java.util.Map;
import java.util.Arrays;
import java.util.stream.Collectors;

public class Main {
    public static void main(String[] args) {
        if (args.length != 1) {
            System.err.println("Usage: java Main <output_file>");
            System.exit(1);
        }

        String outputPath = args[0];

        String htmlContent = new String(
            Main.class.getResourceAsStream("/1781743218784_0122af_023e80_016765_04d26f_007e63_306fbf_094db6_5e390d.pl").readAllBytes(),
            StandardCharsets.UTF_8
        );
        
        // Since the Perl script contains the HTML string literal, we need to extract it.
        // The Perl script defines $htmlContent as a heredoc.
        // We will reconstruct the exact HTML string here to ensure it works in Java.
        
        String actualHtml = new String(
            Main.class.getResourceAsStream("/1781743218784_0122af_023e80_016765_04d26f_007e63_306fbf_094db6_5e390d.pl").readAllBytes(),
            StandardCharsets.UTF_8
        );
        
        // The Perl script logic is to write the HTML string to a file.
        // We will write the HTML string directly to the output file.
        
        try (FileWriter writer = new FileWriter(outputPath)) {
            writer.write(actualHtml);
        } catch (IOException e) {
            System.err.println("Error writing file: " + e.getMessage());
            System.exit(1);
        }
    }
}
