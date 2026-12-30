package org.mineap.nndd.util {
    import flash.desktop.NativeProcess;
    import flash.desktop.NativeProcessStartupInfo;
    import flash.events.Event;
    import flash.events.IOErrorEvent;
    import flash.events.NativeProcessExitEvent;
    import flash.events.ProgressEvent;
    import flash.filesystem.File;
    import flash.system.Capabilities;
    import flash.utils.ByteArray;

    import org.mineap.nndd.LogManager;

    /**
     * NNDD-RE (Electron 版) を探して、ログイン情報の受け渡しを頼む。
     *
     * NNDD-RE が起動していなくても、コマンド URL (nndd-re-cmd://) で起動し、渡し終えると自動で終了する。
     * ログイン情報は URL には載らず、SessionLoginReceiver が受け取る。
     */
    public class NnddReLauncher {

        /** 配布ページ */
        public static const SITE_URL: String = "https://github.com/NNDD-Rebuild/NNDD-RE/releases/latest";

        private static const SYSTEM_DIR: String = "C:\\Windows\\System32\\";
        private static const REG_KEY: String = "HKCU\\Software\\Classes\\nndd-re-cmd\\shell\\open\\command";

        // 終了を待つ間に破棄されないよう、参照を持っておく
        private static var _process: NativeProcess = null;
        /** コマンド URL の起動先が登録されていて、URL を開くだけで起動できるか */
        private static var _isRegistered: Boolean = false;

        public static function get isWindows(): Boolean {
            return Capabilities.os.toLowerCase().indexOf("win") == 0;
        }

        /**
         * インストール済みの NNDD-RE を探す。
         *
         * @param callback function(exe: File): void 。見つからなければ null
         */
        public static function find(callback: Function): void {
            if (!isWindows) {
                var app: File = new File("/Applications/NNDD-RE.app");
                callback(app.exists ? app : null);
                return;
            }

            // NNDD-RE は起動するたびに、自分の場所をコマンド URL の起動先として登録する。
            // アンインストールしても登録は残るので、ファイルがあるかも確かめる
            var output: ByteArray = new ByteArray();
            var remaining: int = 2;
            var process: NativeProcess = new NativeProcess();
            var finished: Function = function (event: Event): void {
                process.removeEventListener(event.type, finished);
                if (--remaining > 0) {
                    return;
                }
                _process = null;
                output.position = 0;
                // reg.exe は、日本語版の Windows では Shift_JIS で出力する
                var match: Array = output.readMultiByte(output.length, "shift_jis").match(/"([^"]+\.exe)"/i);
                var exe: File = match != null ? toFile(match[1]) : null;
                _isRegistered = exe != null;
                callback(exe != null ? exe : defaultInstallation());
            };
            process.addEventListener(ProgressEvent.STANDARD_OUTPUT_DATA, function (event: ProgressEvent): void {
                process.standardOutput.readBytes(output, output.length);
            });
            process.addEventListener(IOErrorEvent.STANDARD_OUTPUT_IO_ERROR, function (event: IOErrorEvent): void {
                LogManager.instance.addLog("NNDD-RE の場所を読み取れませんでした:" + event.text);
            });
            process.addEventListener(Event.STANDARD_OUTPUT_CLOSE, finished);
            process.addEventListener(NativeProcessExitEvent.EXIT, finished);

            try {
                var info: NativeProcessStartupInfo = new NativeProcessStartupInfo();
                info.executable = new File(SYSTEM_DIR + "reg.exe");
                info.arguments = new <String>["query", REG_KEY, "/ve"];
                _process = process;
                process.start(info);
            } catch (error: Error) {
                _process = null;
                _isRegistered = false;
                LogManager.instance.addLog("NNDD-RE の場所を調べられませんでした:" + error);
                callback(defaultInstallation());
            }
        }

        /** インストールしたまま一度も起動していないと登録が無いので、既定のインストール先も見る */
        private static function defaultInstallation(): File {
            return toFile(File.userDirectory.resolvePath("AppData/Local/Programs/nndd-re/NNDD-RE.exe").nativePath);
        }

        private static function toFile(path: String): File {
            try {
                var file: File = new File(path);
                return file.exists ? file : null;
            } catch (error: Error) {
                LogManager.instance.addLog("NNDD-RE の場所が不正です:" + error);
            }
            return null;
        }

        /**
         * NNDD-RE に、ログイン情報を渡すよう頼む。
         *
         * @param exe find() で見つかったもの
         * @param code ペアリングコード
         * @param accountId 前回受け取ったアカウントの ID。null なら NNDD-RE の画面で選ぶ
         */
        public static function requestLogin(exe: File, code: String, accountId: String): void {
            var url: String = "nndd-re-cmd://sendLogin/" + code + (accountId != null ? "/" + accountId : "");
            var info: NativeProcessStartupInfo = new NativeProcessStartupInfo();
            if (isWindows) {
                // start を挟んで、NNDD を閉じても NNDD-RE が道連れにならないようにする(最初の "" はウィンドウタイトル)
                info.executable = new File(SYSTEM_DIR + "cmd.exe");
                info.arguments = _isRegistered ? new <String>["/c", "start", "", url]
                                               : new <String>["/c", "start", "", exe.nativePath, url];
            } else {
                info.executable = new File("/usr/bin/open");
                info.arguments = new <String>[url];
            }
            new NativeProcess().start(info);
        }
    }
}
