package org.mineap.nndd.util {
    import flash.desktop.NativeProcess;
    import flash.desktop.NativeProcessStartupInfo;
    import flash.events.Event;
    import flash.events.EventDispatcher;
    import flash.events.IOErrorEvent;
    import flash.events.NativeProcessExitEvent;
    import flash.events.ProgressEvent;
    import flash.events.SecurityErrorEvent;
    import flash.filesystem.File;
    import flash.filesystem.FileMode;
    import flash.filesystem.FileStream;
    import flash.net.URLLoader;
    import flash.net.URLRequest;
    import flash.net.URLStream;
    import flash.utils.ByteArray;

    import org.mineap.nndd.LogManager;

    /**
     * NNDD-RE の最新版のインストーラーをダウンロードして実行する(Windows のみ)。
     * 状態が変わるたびに Event.CHANGE を、終わると(失敗しても) Event.COMPLETE を送出する。失敗したかは isFailed で分かる。
     */
    public class NnddReInstaller extends EventDispatcher {

        private static const LATEST_URL: String = "https://api.github.com/repos/NNDD-Rebuild/NNDD-RE/releases/latest";
        /** これ以外の場所にあるファイルは実行しない */
        private static const DOWNLOAD_PREFIX: String = "https://github.com/NNDD-Rebuild/NNDD-RE/releases/download/";

        private var _message: String = "";
        private var _isFailed: Boolean = false;
        private var _isFinished: Boolean = false;
        private var _loader: URLLoader = null;
        private var _stream: URLStream = null;
        private var _fileStream: FileStream = null;
        private var _process: NativeProcess = null;
        private var _file: File = null;
        private var _size: Number = 0;
        private var _loaded: Number = 0;
        private var _sha256: String = null;

        /** 画面に表示する、現在の状態や失敗の理由 */
        public function get message(): String {
            return _message;
        }

        public function get isFailed(): Boolean {
            return _isFailed;
        }

        public function install(): void {
            update("NNDD-RE の最新版を調べています...");
            _loader = new URLLoader();
            _loader.addEventListener(Event.COMPLETE, onLatestLoaded);
            _loader.addEventListener(IOErrorEvent.IO_ERROR, onLoadError);
            _loader.addEventListener(SecurityErrorEvent.SECURITY_ERROR, onLoadError);
            _loader.load(new URLRequest(LATEST_URL));
        }

        /** 中止する。インストーラーの実行を始めた後は、インストーラー側で中止する */
        public function cancel(): void {
            if (!_isFinished) {
                _isFinished = true;
                cleanup();
            }
        }

        private function update(message: String): void {
            _message = message;
            dispatchEvent(new Event(Event.CHANGE));
        }

        private function onLoadError(event: Event): void {
            fail("ダウンロードに失敗しました。" + event["text"]);
        }

        private function onLatestLoaded(event: Event): void {
            var url: String = null;
            try {
                for each(var asset: Object in JSON.parse(String(_loader.data)).assets) {
                    if (/-setup\.exe$/.test(asset.name)) {
                        url = asset.browser_download_url;
                        _size = asset.size;
                        var digest: Array = String(asset.digest).match(/^sha256:([0-9a-f]{64})$/);
                        _sha256 = digest != null ? digest[1] : null;
                    }
                }
            } catch (error: Error) {
                fail("最新版の情報を読み取れませんでした。" + error.message);
                return;
            }
            if (url == null || url.indexOf(DOWNLOAD_PREFIX) != 0 || _sha256 == null) {
                fail("インストーラーが見つかりませんでした。");
                return;
            }

            LogManager.instance.addLog("NNDD-RE のダウンロードを開始:" + url);
            try {
                _file = File.createTempDirectory().resolvePath("NNDD-RE-setup.exe");
                _fileStream = new FileStream();
                _fileStream.open(_file, FileMode.WRITE);
            } catch (error: Error) {
                fail("保存先に書き込めません。" + error.message);
                return;
            }
            _stream = new URLStream();
            _stream.addEventListener(ProgressEvent.PROGRESS, onProgress);
            _stream.addEventListener(Event.COMPLETE, onDownloaded);
            _stream.addEventListener(IOErrorEvent.IO_ERROR, onLoadError);
            _stream.addEventListener(SecurityErrorEvent.SECURITY_ERROR, onLoadError);
            _stream.load(new URLRequest(url));
        }

        private function onProgress(event: ProgressEvent): void {
            if (saveReceived()) {
                var mb: Number = 1024 * 1024;
                update("NNDD-RE をダウンロードしています... " + int(_loaded / mb) + " / " + int(_size / mb) + " MB");
            }
        }

        /** 受信済みのデータをファイルに書き出す。失敗したら false を返す */
        private function saveReceived(): Boolean {
            try {
                var bytes: ByteArray = new ByteArray();
                if (_stream.bytesAvailable > 0) {
                    _stream.readBytes(bytes);
                    _fileStream.writeBytes(bytes);
                    _loaded += bytes.length;
                }
                return true;
            } catch (error: Error) {
                fail("ファイルの書き込みに失敗しました。" + error.message);
            }
            return false;
        }

        private function onDownloaded(event: Event): void {
            if (!saveReceived()) {
                return;
            }
            closeStreams();
            update("ダウンロードしたファイルを確認しています...");

            var output: ByteArray = new ByteArray();
            run(new File("C:\\Windows\\System32\\certutil.exe"), new <String>["-hashfile", _file.nativePath, "SHA256"], output,
                function (exitCode: Number): void {
                    // メッセージ部分は文字コードが環境で変わり、古い Windows は空白を挟むため、英数字だけを取り出して比べる
                    var text: String = "";
                    for (var i: int = 0; i < output.length; i++) {
                        var char: String = String.fromCharCode(output[i]);
                        if (/[0-9A-Za-z]/.test(char)) {
                            text += char.toLowerCase();
                        }
                    }
                    if (text.indexOf(_sha256) == -1) {
                        fail("ダウンロードしたファイルが壊れているか、想定と異なる内容です。");
                        return;
                    }
                    runInstaller();
                });
        }

        private function runInstaller(): void {
            update("NNDD-RE をインストールしています...");
            // インストーラーが起動した NNDD-RE が出力を引き継ぐと、出力の終わりが来ないので、終了だけを待つ
            run(_file, new <String>[], null, function (exitCode: Number): void {
                if (exitCode != 0) {
                    fail("インストーラーが途中で終了しました。(" + exitCode + ")");
                    return;
                }
                LogManager.instance.addLog("NNDD-RE をインストールしました");
                _isFinished = true;
                cleanup();
                update("NNDD-RE をインストールしました。");
                dispatchEvent(new Event(Event.COMPLETE));
            });
        }

        /**
         * 実行して、終了を待つ。
         *
         * @param output 出力の保存先。渡すと、出力の終わりも待つ(終了とどちらが先に届くかは決まっていない)
         */
        private function run(exe: File, args: Vector.<String>, output: ByteArray, callback: Function): void {
            var process: NativeProcess = new NativeProcess();
            var remaining: int = output != null ? 2 : 1;
            var exitCode: Number = 0;
            var finished: Function = function (event: Event): void {
                process.removeEventListener(event.type, finished);
                if (event is NativeProcessExitEvent) {
                    exitCode = NativeProcessExitEvent(event).exitCode;
                }
                if (--remaining == 0 && !_isFinished) {
                    _process = null;
                    callback(exitCode);
                }
            };
            if (output != null) {
                process.addEventListener(ProgressEvent.STANDARD_OUTPUT_DATA, function (event: ProgressEvent): void {
                    process.standardOutput.readBytes(output, output.length);
                });
                process.addEventListener(Event.STANDARD_OUTPUT_CLOSE, finished);
            }
            process.addEventListener(NativeProcessExitEvent.EXIT, finished);
            try {
                var info: NativeProcessStartupInfo = new NativeProcessStartupInfo();
                info.executable = exe;
                info.arguments = args;
                _process = process;
                process.start(info);
            } catch (error: Error) {
                fail(exe.name + " を実行できませんでした。" + error.message);
            }
        }

        private function fail(message: String): void {
            if (_isFinished) {
                return;
            }
            _isFinished = true;
            _isFailed = true;
            LogManager.instance.addLog("NNDD-RE のインストールに失敗:" + message);
            cleanup();
            update("NNDD-RE をインストールできませんでした。" + message);
            dispatchEvent(new Event(Event.COMPLETE));
        }

        private function closeStreams(): void {
            if (_loader != null) {
                _loader.removeEventListener(Event.COMPLETE, onLatestLoaded);
                try {
                    _loader.close();
                } catch (error: Error) {
                    trace(error);
                }
                _loader = null;
            }
            if (_stream != null) {
                _stream.removeEventListener(ProgressEvent.PROGRESS, onProgress);
                _stream.removeEventListener(Event.COMPLETE, onDownloaded);
                _stream.removeEventListener(IOErrorEvent.IO_ERROR, onLoadError);
                _stream.removeEventListener(SecurityErrorEvent.SECURITY_ERROR, onLoadError);
                try {
                    _stream.close();
                } catch (error: Error) {
                    trace(error);
                }
                _stream = null;
            }
            if (_fileStream != null) {
                _fileStream.close();
                _fileStream = null;
            }
        }

        private function cleanup(): void {
            closeStreams();
            // 実行中のプログラムがあれば、そのファイルは消せない(一時フォルダなので残っても構わない)
            try {
                if (_file != null && _process == null) {
                    _file.parent.deleteDirectory(true);
                }
            } catch (error: Error) {
                LogManager.instance.addLog("一時ファイルを削除できませんでした:" + _file.nativePath + ":" + error);
            }
            _process = null;
        }
    }
}
