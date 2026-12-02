// abstraction-provenance: {"artifact_sha256": "6afdc3c0e617514c8e8213aba88d53ccebb79b115ba96cfcb9019460788f0475", "source_sha256": "eaf7c1b9d4ce662922c771188667edd2de81df1b7322f1413bed8305d21ccde2", "target_language": "c"}
// cli.js — portiert nach c
// Quelle: javascript, OpenClaw@gateway1:skills/model-usage/cli.js
// auch in: OpenClaw@gateway2:skills/model-usage/cli.js
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

// Vorwärtsdeklarationen
typedef struct ModelUsageSkill ModelUsageSkill;
struct ModelUsageSkill {
    void (*run)(ModelUsageSkill* self, int argc, char* argv[]);
};

// Funktion zur Extraktion der Kommandozeilenargumente ohne dem Programmnamen
char** slice_argv(int argc, char* argv[], int start_index, int* result_argc) {
    if (start_index >= argc) {
        *result_argc = 0;
        return NULL;
    }
    
    *result_argc = argc - start_index;
    char** result = malloc(*result_argc * sizeof(char*));
    
    for (int i = 0; i < *result_argc; i++) {
        result[i] = argv[start_index + i];
    }
    
    return result;
}

// Simulierte Implementierung der run-Methode
void model_usage_skill_run(ModelUsageSkill* self, int argc, char* argv[]) {
    // Hier würde normalerweise die Logik aus index.js implementiert
    // Da diese nicht verfügbar ist, geben wir eine Meldung aus
    printf("ModelUsageSkill wurde aufgerufen mit %d Argumenten:\n", argc);
    for (int i = 0; i < argc; i++) {
        printf("  [%d]: %s\n", i, argv[i]);
    }
}

// Konstruktor für ModelUsageSkill
ModelUsageSkill* create_model_usage_skill() {
    ModelUsageSkill* skill = malloc(sizeof(ModelUsageSkill));
    skill->run = model_usage_skill_run;
    return skill;
}

// Destruktor für ModelUsageSkill
void destroy_model_usage_skill(ModelUsageSkill* skill) {
    free(skill);
}

int main(int argc, char* argv[]) {
    ModelUsageSkill* skill = create_model_usage_skill();
    
    // Überspringe das erste Argument (Programmname) wie in process.argv.slice(2)
    int sliced_argc;
    char** sliced_argv = slice_argv(argc, argv, 1, &sliced_argc);
    
    skill->run(skill, sliced_argc, sliced_argv);
    
    // Aufräumen
    destroy_model_usage_skill(skill);
    // sliced_argv muss nicht freigegeben werden, da es Zeiger auf argv enthält
    
    return 0;
}
