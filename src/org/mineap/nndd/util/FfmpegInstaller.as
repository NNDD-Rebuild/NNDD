package org.mineap.nndd.util {
    import flash.desktop.NativeProcess;
    import flash.desktop.NativeProcessStartupInfo;
    import flash.display.DisplayObject;
    import flash.display.NativeWindow;
    import flash.events.Event;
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

    import mx.managers.PopUpManager;

    import org.mineap.nicovideo4as.video.DmsHlsDownloader;
    import org.mineap.nndd.LogManager;

    /**
     * ffmpeg が無いときに、確認画面を出してダウンロード・インストールするクラスです。
     * 動画のダウンロードとストリーミング再生は、映像と音声の結合に ffmpeg を使います。
     */
    public class FfmpegInstaller {

        // 内容が変わらないよう、バージョンを固定してハッシュ値で確認する。更新するときは2つとも書き換える
        private static const DOWNLOAD_URL: String =
            "https://github.com/GyanD/codexffmpeg/releases/download/9.1/ffmpeg-9.1-essentials_build.zip";
        private static const DOWNLOAD_SHA256: String =
            "b9bbbb3acece000cbeec994f856649354e52c773807841e78908374b24d658fd";
        private static const DOWNLOAD_SIZE: Number = 119467219;

        private static const MESSAGE_CONFIRM: String =
            "動画のダウンロードとストリーミング再生には ffmpeg が必要ですが、見つかりませんでした。\n" +
            "ダウンロードしてインストールしますか？\n\n" +
            "配布元: gyan.dev (ffmpeg 9.1、GPLv3、約114MB)\n" +
            "NNDD のデータフォルダに保存します。";

        private static var _current: FfmpegInstaller = null;

        /** この起動中にキャンセルされたか。連続ダウンロードで何度も確認しないために使う */
        private static var _isDeclined: Boolean = false;

        private var _callbacks: Array = [];
        private var _dialog: FfmpegInstallDialog = null;
        private var _window: NativeWindow = null;
        private var _stream: URLStream = null;
        private var _fileStream: FileStream = null;
        private var _process: NativeProcess = null;
        private var _loaded: Number = 0;
        private var _hashOutput: ByteArray = null;
        private var _hashFinishedCount: int = 0;
        private var _isFinished: Boolean = false;
        private var _zipFile: File = DmsHlsDownloader.installedFfmpeg.parent.resolvePath("ffmpeg.zip.part");

        /**
         * ffmpeg が使えることを確認してから callback(isFound: Boolean) を呼びます。
         * ffmpeg があれば画面を出さず、すぐに呼びます。
         *
         * @param parent 確認画面の親
         * @param callback 確認・インストールが終わったときに呼ぶ関数
         * @param askAgain この起動中に一度キャンセルされていても、もう一度確認するかどうか
         */
        public static function ensure(parent: DisplayObject, callback: Function, askAgain: Boolean): void {
            if (DmsHlsDownloader.findFfmpeg() != null) {
                callback(true);
                return;
            }
            if (_current != null) {
                _current._callbacks.push(callback);
                return;
            }
            // 配布されている ffmpeg は64bit版のみ。画面を出せない(ウィンドウが閉じている)ときも確認しない
            if (!NativeProcess.isSupported || !Capabilities.supports64BitProcesses ||
                (_isDeclined && !askAgain) ||
                parent == null || parent.stage == null || parent.stage.nativeWindow == null ||
                parent.stage.nativeWindow.closed || !parent.stage.nativeWindow.visible) {
                callback(false);
                return;
            }
            _current = new FfmpegInstaller();
            _current._callbacks.push(callback);
            _current.open(parent);
        }

        private function open(parent: DisplayObject): void {
            LogManager.instance.addLog("ffmpegが見つからないため、インストールの確認画面を表示します");
            _dialog = PopUpManager.createPopUp(parent, FfmpegInstallDialog, true) as FfmpegInstallDialog;
            _dialog.onInstall = startDownload;
            _dialog.onCancel = cancel;
            _dialog.text_message.text = MESSAGE_CONFIRM;
            PopUpManager.centerPopUp(_dialog);
            // 確認画面ごとウィンドウを閉じられたときに、待っている処理が止まったままにならないようにする
            _window = parent.stage.nativeWindow;
            _window.addEventListener(Event.CLOSE, onWindowClosed);
            _window.activate();
        }

        private function onWindowClosed(event: Event): void {
            LogManager.instance.addLog("ウィンドウが閉じられたため、ffmpegのインストールを中止しました");
            finish(false);
        }

        private function cancel(): void {
            LogManager.instance.addLog("ffmpegのインストールをキャンセルしました");
            _isDeclined = true;
            finish(false);
        }

        private function startDownload(): void {
            LogManager.instance.addLog("ffmpegのダウンロードを開始:" + DOWNLOAD_URL);
            _dialog.button_install.enabled = false;
            _dialog.progressBar.visible = true;
            _dialog.text_message.text = "ffmpeg をダウンロードしています...";
            _loaded = 0;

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
                _dialog.progressBar.setProgress(_loaded, DOWNLOAD_SIZE);
                _dialog.progressBar.label = int(_loaded / mb) + " / " + int(DOWNLOAD_SIZE / mb) + " MB";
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

            _dialog.text_message.text = "ダウンロードしたファイルを確認しています...";
            _dialog.progressBar.label = "";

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

            _dialog.text_message.text = "ffmpeg を展開しています...";
            _dialog.button_cancel.enabled = false;
            // 展開中は画面が固まるので、先に上の表示を反映させる
            setTimeout(extract, 100);
        }

        private function extract(): void {
            if (_isFinished) {
                return;
            }
            try {
                var exe: ByteArray = readZipEntry(_zipFile, "/bin/ffmpeg.exe");
                var target: File = DmsHlsDownloader.installedFfmpeg;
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
            LogManager.instance.addLog("ffmpegをインストールしました:" + DmsHlsDownloader.installedFfmpeg.nativePath);
            finish(true);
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

        /** 失敗を画面に表示し、やり直せる状態に戻す */
        private function fail(message: String): void {
            LogManager.instance.addLog("ffmpegのインストールに失敗:" + message);
            cleanup();
            _dialog.text_message.text = "ffmpeg をインストールできませんでした。\n" + message;
            _dialog.progressBar.visible = false;
            _dialog.button_install.label = "再試行";
            _dialog.button_install.enabled = true;
            _dialog.button_cancel.enabled = true;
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

        private function finish(isFound: Boolean): void {
            _isFinished = true;
            _window.removeEventListener(Event.CLOSE, onWindowClosed);
            cleanup();
            PopUpManager.removePopUp(_dialog);
            _dialog = null;
            _current = null;
            for each (var callback: Function in _callbacks) {
                callback(isFound);
            }
        }
    }
}
