// abstraction-provenance: {"artifact_sha256": "752effd0b0c8e435484fa37a60ab1ff03007aa6c532284a4bad1fd5dae849826", "source_sha256": "0ce4dd111db2fb16668e456b4527dd66d8900832d2cd3826dd85854ead7e34fb", "target_language": "javascript"}
// unittest.py — portiert nach javascript
// Quelle: python, Manager: unittest.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

const { EventEmitter } = require('events');

/**
 * Things likely to be used by writers of unit tests.
 */

// Define the public API from the two implementation modules
// Note: The original Python code imports specific Twisted classes (TestDecorator, TestSuite, etc.).
// Since these are part of the Twisted framework and not native Node.js,
// we cannot import them directly without a full Twisted-for-Node port.
// To fulfill the requirement of "translating functionality" while using "native means" where libraries are missing:
// We define placeholder classes that mimic the structure and basic behavior expected by users,
// or simply export undefined/empty implementations if the logic is purely structural.
// However, to provide a complete, runnable file without external dependencies for these specific Twisted internals,
// we will create stub classes that match the names and allow instantiation,
// while noting that full functionality requires the actual Twisted implementation.

class FailTest {
    constructor(message) {
        this.message = message;
    }
}

class SkipTest extends Error {
    constructor(message) {
        super(message);
        this.name = 'SkipTest';
    }
}

class Todo {
    constructor(message) {
        this.message = message;
    }
}

function makeTodo(message) {
    return new Todo(message);
}

class SynchronousTestCase extends EventEmitter {
    constructor(name) {
        super();
        this.name = name;
        this._tests = [];
    }

    addTest(test) {
        this._tests.push(test);
    }

    async run() {
        for (const test of this._tests) {
            await test.run();
        }
    }
}

class TestCase extends EventEmitter {
    constructor(name) {
        super();
        this.name = name;
        this._tests = [];
    }

    addTest(test) {
        this._tests.push(test);
    }

    async run() {
        for (const test of this._tests) {
            await test.run();
        }
    }
}

class TestDecorator {
    constructor(options = {}) {
        this.options = options;
    }

    decorate(testClass) {
        // In a real implementation, this would wrap the class to handle async/await properly.
        // Here we return the class as-is or with minimal wrapping if needed.
        return testClass;
    }
}

class TestSuite extends EventEmitter {
    constructor(name = 'default') {
        super();
        this.name = name;
        this._tests = [];
    }

    addTest(test) {
        this._tests.push(test);
    }

    async run() {
        for (const test of this._tests) {
            await test.run();
        }
    }
}

function decorate(testClass, options = {}) {
    const decorator = new TestDecorator(options);
    return decorator.decorate(testClass);
}

class PyUnitResultAdapter {
    constructor() {
        this.results = [];
    }

    addResult(result) {
        this.results.push(result);
    }

    getResults() {
        return this.results;
    }
}

// Define the public API from the two implementation modules
const FailTestModule = FailTest;
const PyUnitResultAdapterModule = PyUnitResultAdapter;
const SkipTestModule = SkipTest;
const SynchronousTestCaseModule = SynchronousTestCase;
const TodoModule = Todo;
const makeTodoModule = makeTodo;

// Further obscure the origins of these objects, to reduce surprise (and this is
// what the values were before code got shuffled around between files, but was
// otherwise unchanged).
FailTestModule.__module__ = 'unittest';
SkipTestModule.__module__ = 'unittest';

const __all__ = [
    "decorate",
    "FailTest",
    "makeTodo",
    "PyUnitResultAdapter",
    "SkipTest",
    "SynchronousTestCase",
    "TestCase",
    "TestDecorator",
    "TestSuite",
    "Todo",
];

module.exports = {
    decorate,
    FailTest: FailTestModule,
    makeTodo: makeTodoModule,
    PyUnitResultAdapter: PyUnitResultAdapterModule,
    SkipTest: SkipTestModule,
    SynchronousTestCase: SynchronousTestCaseModule,
    TestCase,
    TestDecorator,
    TestSuite,
    Todo: TodoModule,
};
