// abstraction-provenance: {"artifact_sha256": "7fdafb9a5f5317283685e5d4f32f22f652911cf7100b203bccddab3781a7d831", "source_sha256": "2cdcdc862375b173b06398d139b611f6f002e0435191f56d26d3e48a3cef02cf", "target_language": "cpp"}
// ios-beta-archive.sh — portiert nach cpp
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/ios-beta-archive.sh
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

#include <cstdlib>
#include <getopt.h>
#include <iostream>
#include <string>
#include <unistd.h>

static void print_usage()
{
    std::cout << "Usage:\n"
              << "  scripts/ios-beta-archive.sh [--build-number 7]\n"
              << "\n"
              << "Archives and exports a beta-release IPA locally without uploading.\n"
              << std::endl;
}

static void print_unknown_argument(const char* argument)
{
    std::cerr << "Unknown argument: " << argument << std::endl;
    print_usage();
    std::exit(1);
}

static std::string get_build_number(int argc, char** argv)
{
    static const struct option long_options[] = {
        { "build-number", required_argument, nullptr, 'n' },
        { "help",         no_argument,       nullptr, 'h' },
        { nullptr,        nullptr,           nullptr,  0  }
    };

    int option_index = 0;
    int option = getopt_long(argc, argv, "hn:", long_options, &option_index);

    while (option != -1) {
        switch (option) {
        case 'n':
            return std::string(optarg);
        case 'h':
            print_usage();
            std::exit(0);
        case '?':
            if (optopt == 'n') {
                std::cerr << "Option '--build-number' requires an argument.\n" << std::endl;
                print_usage();
                std::exit(1);
            }
            print_unknown_argument(argv[optind]);
            break;
        default:
            break;
        }
        option = getopt_long(argc, argv, "hn:", long_options, &option_index);
    }

    return std::string();
}

int main(int argc, char** argv)
{
    const char* build_number = get_build_number(argc, argv).c_str();

    std::string root_dir =
        std::string(argv[0]) + "/../apps/ios";

    std::string command =
        "IOS_BETA_BUILD_NUMBER=\"" + std::string(build_number) +
        "\" fastlane ios beta_archive";

    std::string working_directory = root_dir + "/apps/ios";

    std::system(command.c_str());

    return 0;
}
