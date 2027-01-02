#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "8d69d0c282be1e5e1139759b6ebedb82c46938d4a9b6652d0fbd94b17d24e708", "source_sha256": "3b5fde82a6f8ce308b9d0933afea6a7b4f7ec4fecbfdad1d3c0c92d82cd392c1", "target_language": "javascript"}
// test_roots.py — portiert nach javascript
// Quelle: python, Manager: test_roots.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

"use strict";

const { Request } = require("twisted/web");
const { Collection } = require("twisted/web");
const { ConstraintViolation } = require("twisted/trial");

class RootsTests extends Object {
    constructor() {
        super();
    }

    testExceptions() {
        const request = new Request();
        try {
            request.write(Buffer.from("blah"));
        } catch (e) {
            if (!(e instanceof NotImplementedError)) {
                this.fail();
            }
        }
        try {
            request.finish();
        } catch (e) {
            if (!(e instanceof NotImplementedError)) {
                this.fail();
            }
        }
    }

    testCollection() {
        const collection = new Collection();
        collection.putEntity("x", "test");
        if (collection.getStaticEntity("x") !== "test") {
            this.fail();
        }
        collection.delEntity("x");
        if (collection.getStaticEntity("x") !== null) {
            this.fail();
        }
        try {
            collection.storeEntity("x", null);
        } catch (e) {
            if (!(e instanceof NotImplementedError)) {
                this.fail();
            }
        }
        try {
            collection.removeEntity("x", null);
        } catch (e) {
            if (!(e instanceof NotImplementedError)) {
                this.fail();
            }
        }
    }

    testConstrained() {
        class constClass extends Object {
            constructor() {
                super();
                this._nameConstraint = function(name) {
                    return name === "x";
                };
            }
            putEntity(name, value) {
                if (!this._nameConstraint(name)) {
                    throw new ConstraintViolation();
                }
                return null;
            }
        }

        const c = new constClass();
        if (c.putEntity("x", "test") !== null) {
            this.fail();
        }
        try {
            c.putEntity("y", "test");
        } catch (e) {
            if (!(e instanceof ConstraintViolation)) {
                this.fail();
            }
        }
    }

    testHomogenous() {
        const h = new Object();
        h.entityType = Number;
        h.putEntity("a", 1);
        if (h.getStaticEntity("a") !== 1) {
            this.fail();
        }
        try {
            h.putEntity("x", "y");
        } catch (e) {
            if (!(e instanceof ConstraintViolation)) {
                this.fail();
            }
        }
    }

    fail() {
        throw new Error("Test failed");
    }
}

const suite = new RootsTests();
suite.testExceptions();
suite.testCollection();
suite.testConstrained();
suite.testHomogenous();
