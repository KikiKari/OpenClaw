#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "de11bb05317c475930d1d6451653d71def231c347ed087651eb37bdc8f123fab", "source_sha256": "db8bfc75ad5f68242dc8d97c98f9e2fce9da1f53a16e332ed538003f7afdc45d", "target_language": "javascript"}
// host.py — portiert nach javascript
// Quelle: python, Manager: host.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

const { PluginManager } = require('pluggy');
const { hookspecs } = require('./eggsample/hookspecs');
const { lib } = require('./eggsample/lib');

const condimentsTray = { "pickled walnuts": 13, "steak sauce": 4, "mushy peas": 2 };

/**
 * Holt den PluginManager.
 * @returns {PluginManager} Der initialisierte PluginManager.
 */
function getPluginManager() {
    const pm = new PluginManager("eggsample");
    pm.addHookspecs(hookspecs);
    // In einer Node.js-Umgebung wird setuptools_entrypoints durch das Laden von Modulen simuliert.
    // Da wir die tatsächliche Setuptools-Integration nicht nachbilden können,
    // wird dieser Teil hier übersprungen oder vereinfacht, da die Abhängigkeit von externen
    // Setuptools-Mechanismen in Node.js nicht direkt existiert.
    // pm.load_setuptools_entrypoints("eggsample");
    pm.register(lib);
    return pm;
}

class EggsellentCook {
    static FAVORITE_INGREDIENTS = ["egg", "egg", "egg"];

    /**
     * @param {object} hook - Der Hook-Manager.
     */
    constructor(hook) {
        this.hook = hook;
        this.ingredients = null;
    }

    /**
     * Fügt die Zutaten hinzu, indem er die eigenen Zutaten mit den von Hooks bereitgestellten kombiniert.
     */
    addIngredients() {
        // Ruft den Hook auf und sammelt alle zurückgegebenen Listen
        const results = this.hook.eggsample_add_ingredients(
            { ingredients: EggsellentCook.FAVORITE_INGREDIENTS }
        );

        const myIngredients = [...EggsellentCook.FAVORITE_INGREDIENTS];
        
        // Flacht die Liste von Listen aus, die von den Hooks zurückgegeben wird
        const otherIngredients = results.flat();
        
        this.ingredients = [...myIngredients, ...otherIngredients];
    }

    /**
     * Mischt die Zutaten zufällig.
     */
    prepareTheFood() {
        // Implementiert eine einfache Fisher-Yates-Mischung
        for (let i = this.ingredients.length - 1; i > 0; i--) {
            const j = Math.floor(Math.random() * (i + 1));
            [this.ingredients[i], this.ingredients[j]] = [this.ingredients[j], this.ingredients[i]];
        }
    }

    /**
     * Serviert das Essen und gibt die Ergebnisse aus.
     */
    serveTheFood() {
        // Ruft den Hook für Condiments auf
        const condimentComments = this.hook.eggsample_prep_condiments(
            { condiments: condimentsTray }
        );

        console.log(`Your food. Enjoy some ${this.ingredients.join(', ')}`);
        console.log(`Some condiments? We have ${Object.keys(condimentsTray).join(', ')}`);
        
        if (condimentComments && condimentComments.length > 0) {
            console.log(condimentComments.join("\n"));
        }
    }
}

/**
 * Hauptfunktion des Programms.
 */
function main() {
    const pm = getPluginManager();
    const cook = new EggsellentCook(pm.hook);
    cook.addIngredients();
    cook.prepareTheFood();
    cook.serveTheFood();
}

main();
