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
    import flash.net.URLRequest;
    import flash.net.URLStream;
    import flash.system.Capabilities;
    import flash.utils.ByteArray;
    import flash.utils.Endian;
    import flash.utils.setTimeout;

    import org.mineap.nndd.LogManager;

    /**
     * ffmpeg をダウンロードして NNDD のデータフォルダに保存するクラスです。
     * 状態が変わるたびに Event.CHANGE を送出します。
     */
    public class FfmpegInstaller extends EventDispatcher {

        /** 配布元のページ */
        public static const SITE_URL: String = "https://www.gyan.dev/ffmpeg/builds/";

        // 内容が変わらないよう、バージョンを固定してハッシュ値で確認する。更新するときは3つとも書き換える
        private static const DOWNLOAD_URL: String =
            "https://github.com/GyanD/codexffmpeg/releases/download/9.1/ffmpeg-9.1-essentials_build.zip";
        private static const DOWNLOAD_SHA256: String =
            "b9bbbb3acece000cbeec994f856649354e52c773807841e78908374b24d658fd";
        private static const DOWNLOAD_SIZE: Number = 119467219;

        private var _message: String = "";
        private var _progress: Number = 0;
        private var _isInstalling: Boolean = false;
        private var _isExtracting: Boolean = false;
        private var _stream: URLStream = null;
        private var _fileStream: FileStream = null;
        private var _process: NativeProcess = null;
        private var _hashOutput: ByteArray = null;
        private var _hashFinishedCount: int = 0;
        private var _loaded: Number = 0;
        private var _zipFile: File = FfmpegUtil.installedFfmpeg.parent.resolvePath("ffmpeg.zip.part");

        /** 配布されている ffmpeg は64bit版のみ */
        public static function get isSupported(): Boolean {
            return NativeProcess.isSupported && Capabilities.supports64BitProcesses;
        }

        /** 画面に表示する、現在の状態や失敗の理由 */
        public function get message(): String {
            return _message;
        }

        /** ダウンロードの進み具合(0〜1) */
        public function get progress(): Number {
            return _progress;
        }

        public function get isInstalling(): Boolean {
            return _isInstalling;
        }

        /** 展開中は中止できない */
        public function get canCancel(): Boolean {
            return _isInstalling && !_isExtracting;
        }

        private function update(message: String): void {
            _message = message;
            dispatchEvent(new Event(Event.CHANGE));
        }

        public function cancel(): void {
            if (canCancel) {
                LogManager.instance.addLog("ffmpegのインストールをキャンセルしました");
                finish("キャンセルしました。");
            }
        }

        public function install(): void {
            if (_isInstalling) {
                return;
            }
            LogManager.instance.addLog("ffmpegのダウンロードを開始:" + DOWNLOAD_URL);
            _isInstalling = true;
            _loaded = 0;
            _progress = 0;
            update("ダウンロードしています...");

            try {
                _zipFile.parent.createDirectory();
                _fileStream = new FileStream();
                _fileStream.open(_zipFile, FileMode.WRITE);
            } catch (error: Error) {
                fail("保存先に書き込めません。" + error.message);
                return;
            }

            _stream = new URLStream();
            _stream.addEventListener(ProgressEvent.PROGRESS, onProgress);
            _stream.addEventListener(Event.COMPLETE, onDownloaded);
            _stream.addEventListener(IOErrorEvent.IO_ERROR, onDownloadError);
            _stream.addEventListener(SecurityErrorEvent.SECURITY_ERROR, onDownloadError);
            _stream.load(new URLRequest(DOWNLOAD_URL));
        }

        private function onDownloadError(event: Event): void {
            fail("ダウンロードに失敗しました。" + event["text"]);
        }

        private function onProgress(event: ProgressEvent): void {
            if (saveReceived()) {
                var mb: Number = 1024 * 1024;
                _progress = _loaded / DOWNLOAD_SIZE;
                update("ダウンロードしています... " + int(_loaded / mb) + " / " + int(DOWNLOAD_SIZE / mb) + " MB");
            }
        }

        /** 受信済みのデータをファイルに書き出す。失敗したら画面に表示して false を返す */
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

            // 100MB を超えるファイルのハッシュ計算を ActionScript で行うと画面が長く固まるため、Windows 標準の certutil を使う
            try {
                var info: NativeProcessStartupInfo = new NativeProcessStartupInfo();
                info.executable = new File("C:\\Windows\\System32\\certutil.exe");
                info.arguments = new <String>["-hashfile", _zipFile.nativePath, "SHA256"];
                _process = new NativeProcess();
                _hashOutput = new ByteArray();
                _hashFinishedCount = 0;
                _process.addEventListener(ProgressEvent.STANDARD_OUTPUT_DATA, onHashOutput);
                _process.addEventListener(Event.STANDARD_OUTPUT_CLOSE, onHashFinished);
                _process.addEventListener(NativeProcessExitEvent.EXIT, onHashFinished);
                _process.start(info);
            } catch (error: Error) {
                fail("ファイルの確認に失敗しました。" + error.message);
            }
        }

        private function onHashOutput(event: ProgressEvent): void {
            try {
                _process.standardOutput.readBytes(_hashOutput, _hashOutput.length);
            } catch (error: Error) {
                fail("ファイルの確認結果を読み取れませんでした。" + error.message);
            }
        }

        /** certutil の終了と出力の終わりは、どちらが先に届くか決まっていないため、両方を待つ */
        private function onHashFinished(event: Event): void {
            _process.removeEventListener(event.type, onHashFinished);
            if (++_hashFinishedCount < 2) {
                return;
            }
            _process.removeEventListener(ProgressEvent.STANDARD_OUTPUT_DATA, onHashOutput);
            _process = null;

            // メッセージ部分は Windows の言語によって文字コードが変わるため、英数字だけを取り出して調べる。
            // 古い Windows の certutil は1バイトごとに空白を入れて出力するので、空白も取り除かれるこの方法で比べられる
            var output: String = "";
            for (var i: int = 0; i < _hashOutput.length; i++) {
                var char: String = String.fromCharCode(_hashOutput[i]);
                if (/[0-9A-Za-z]/.test(char)) {
                    output += char.toLowerCase();
                }
            }
            if (output.indexOf(DOWNLOAD_SHA256) == -1) {
                fail("ダウンロードしたファイルが壊れているか、想定と異なる内容です。");
                return;
            }

            _isExtracting = true;
            update("展開しています...");
            // 展開中は画面が固まるので、先に上の表示を反映させる
            setTimeout(extract, 100);
        }

        private function extract(): void {
            try {
                var exe: ByteArray = readZipEntry(_zipFile, "/bin/ffmpeg.exe");
                var target: File = FfmpegUtil.installedFfmpeg;
                var temp: File = target.parent.resolvePath("ffmpeg.exe.part");
                var output: FileStream = new FileStream();
                output.open(temp, FileMode.WRITE);
                try {
                    output.writeBytes(exe);
                } finally {
                    output.close();
                }
                exe.clear();
                temp.moveTo(target, true);
            } catch (error: Error) {
                fail("展開に失敗しました。" + error.message);
                return;
            }
            LogManager.instance.addLog("ffmpegをインストールしました:" + FfmpegUtil.installedFfmpeg.nativePath);
            finish("インストールしました。");
        }

        /** zip から、名前が suffix で終わるファイルを1つ取り出す */
        private static function readZipEntry(zip: File, suffix: String): ByteArray {
            var input: FileStream = new FileStream();
            input.endian = Endian.LITTLE_ENDIAN;
            input.open(zip, FileMode.READ);
            try {
                // 末尾にある終端レコード(PK\5\6)から、ファイル一覧の位置を調べる
                var end: Number = zip.size - 22;
                var limit: Number = Math.max(0, end - 0xFFFF);
                for (; end >= limit; end--) {
                    input.position = end;
                    if (input.readUnsignedInt() == 0x06054b50) {
                        break;
                    }
                }
                if (end < limit) {
                    throw new Error("zip の形式が不正です。");
                }
                input.position = end + 10;
                var count: int = input.readUnsignedShort();
                input.position = end + 16;
                var position: Number = input.readUnsignedInt();

                for (var i: int = 0; i < count; i++) {
                    input.position = position + 10;
                    var method: int = input.readUnsignedShort();
                    input.position = position + 20;
                    var compressedSize: uint = input.readUnsignedInt();
                    input.position = position + 28;
                    var nameLength: int = input.readUnsignedShort();
                    var extraLength: int = input.readUnsignedShort();
                    var commentLength: int = input.readUnsignedShort();
                    input.position = position + 42;
                    var offset: Number = input.readUnsignedInt();
                    var name: String = input.readUTFBytes(nameLength);

                    if (name.length >= suffix.length && name.substr(-suffix.length) == suffix) {
                        input.position = offset + 26;
                        var localNameLength: int = input.readUnsignedShort();
                        var localExtraLength: int = input.readUnsignedShort();
                        input.position = offset + 30 + localNameLength + localExtraLength;
                        var data: ByteArray = new ByteArray();
                        input.readBytes(data, 0, compressedSize);
                        if (method == 8) {
                            data.inflate();
                        }
                        return data;
                    }
                    position += 46 + nameLength + extraLength + commentLength;
                }
            } finally {
                input.close();
            }
            throw new Error("zip に ffmpeg.exe がありません。");
        }

        private function fail(message: String): void {
            LogManager.instance.addLog("ffmpegのインストールに失敗:" + message);
            finish("インストールできませんでした。" + message);
        }

        private function closeStreams(): void {
            if (_stream != null) {
                _stream.removeEventListener(ProgressEvent.PROGRESS, onProgress);
                _stream.removeEventListener(Event.COMPLETE, onDownloaded);
                _stream.removeEventListener(IOErrorEvent.IO_ERROR, onDownloadError);
                _stream.removeEventListener(SecurityErrorEvent.SECURITY_ERROR, onDownloadError);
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
            if (_process != null) {
                _process.removeEventListener(ProgressEvent.STANDARD_OUTPUT_DATA, onHashOutput);
                _process.removeEventListener(Event.STANDARD_OUTPUT_CLOSE, onHashFinished);
                _process.removeEventListener(NativeProcessExitEvent.EXIT, onHashFinished);
                if (_process.running) {
                    _process.exit(true);
                }
                _process = null;
            }
            try {
                if (_zipFile.exists) {
                    _zipFile.deleteFile();
                }
            } catch (error: Error) {
                LogManager.instance.addLog("一時ファイルを削除できませんでした:" + _zipFile.nativePath + ":" + error);
            }
        }

        private function finish(message: String): void {
            cleanup();
            _isInstalling = false;
            _isExtracting = false;
            update(message);
        }
    }
}
