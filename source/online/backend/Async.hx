package online.backend;

import sys.thread.Lock;
import sys.thread.Deque;
import haxe.MainLoop;
import flixel.FlxG;

/**
    multi-threaded task manager that schedules tasks to haxe.MainLoop
    it's main purpose is to respect flixel state switches

    TODO as the current codebase is kinda funky to adopt this rn

    example usage:
    ```new Async().then(fetchData).then(STATE, doFlixelStuff).run(mainThreadCatcherCallback);```
**/
class Async {
    var tasks:Deque<AsyncTask>;
    var running:Bool;

    public var flxStateDependent:Bool;
    public var threadLock:Lock;

    public static function init() {
        return new Async();
    }

    /**
        schedules `func` to run on the next MainLoop update
        note: this is not a shoot function as it's never cancellable
    **/
    public static function runOnMain(func:Void->Void) {
        MainLoop.runInMainThread(func);
    }

    private function new() _init();
    private function _init() {
        tasks = new Deque<AsyncTask>();
        running = false;
        flxStateDependent = false;
        threadLock = null;
    }

    /**
        the function that builds the whole async task, it can either run on another thread or main thread
        note: once you `run()` it, `then()` will not accept any tasks
    **/
    public function then(?type:AsyncTaskType = ASYNC, func:Void->Void) {
        if (running) return this;

        if (type == STATE)
            flxStateDependent = true;

        tasks.add({
            type: type,
            func: func
        });
        return this;
    }

    public function run(?exceptionCallback:Dynamic->Void) {
        if (running) return;

        running = true;

        // should always run on the main thread
        function tryExceptionCallback(exc:Dynamic) {
            if (!running) return;

            try {
                if (exceptionCallback != null)
                    exceptionCallback(exc);
                else
                    Log.error('Async task failed: $exc');
            }
            catch (exc2) {
                Log.error('Somehow Async task failed: Task Exc: $exc, Callback Exc: $exc2');
            }

            stop();
        }

        if (flxStateDependent) {
            FlxG.signals.preStateSwitch.addOnce(stop);
        }

        sys.thread.Thread.create(() -> {
            threadLock = new Lock();

            while (running) {
                final task = tasks.pop(false); 
                if (task == null) {
                    running = false;
                    if (flxStateDependent) {
                        flxStateDependent = false;
                        MainLoop.runInMainThread(() -> {
                            FlxG.signals.preStateSwitch.remove(stop);
                        });
                    }
                    break;
                }

                switch (task.type) {
                    case ASYNC:
                        try {
                            if (running) task.func();
                        }
                        catch (exc) {
                            MainLoop.runInMainThread(() -> {
                                tryExceptionCallback(exc);
                                threadLock.release();
                            });
                            threadLock.wait();
                        }
                    case MAIN, STATE:
                        MainLoop.runInMainThread(() -> {
                            try {
                                if (running) task.func();
                            }
                            catch (exc) {
                                tryExceptionCallback(exc);
                            }
                            threadLock.release();
                        });
                        threadLock.wait();
                }
            }
        });
    }

    public function stop() {
        running = false;
        if (threadLock != null)
            threadLock.release();
        threadLock = null;
        while (tasks.pop(false) != null) {}
        if (flxStateDependent)
            FlxG.signals.preStateSwitch.remove(stop);
        flxStateDependent = false;
    }
}

typedef AsyncTask = {
    var func:Void->Void;
    var type:AsyncTaskType;
}

enum AsyncTaskType {
    ASYNC;
    MAIN;
    STATE;
}