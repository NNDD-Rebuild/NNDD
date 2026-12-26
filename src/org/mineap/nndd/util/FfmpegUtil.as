package org.mineap.nndd.util {
    import flash.filesystem.File;

    import org.mineap.nndd.LogManager;
    import org.mineap.util.config.ConfigManager;

    /**
     * 動画の結合に使う ffmpeg を探すクラスです。
     * 通常は ffmpeg を使わずに結合し、設定で選んだときだけ ffmpeg を使います。
     */
    public class FfmpegUtil {

        private static const CONFIG_USE_FFMPEG: String = "useFfmpeg";

        /** NNDD がインストールするときの保存先 */
        public static function get installedFfmpeg(): File {
            // app-storage: のままだと NativeProcess に渡せないことがあるため、実際のパスにする
            return new File(File.applicationStorageDirectory.resolvePath("bin/ffmpeg.exe").nativePath);
        }

        /** 使える ffmpeg を探す。無ければ null */
        public static function findFfmpeg(): File {
            var home: String = File.userDirectory.nativePath;
            var candidates: Array = [
                installedFfmpeg.nativePath,
                "C:\\Program Files\\ffmpeg\\bin\\ffmpeg.exe",
                "C:\\Program Files (x86)\\ffmpeg\\bin\\ffmpeg.exe",
                "C:\\ffmpeg\\bin\\ffmpeg.exe",
                "C:\\ffmpeg\\ffmpeg.exe",
                "C:\\ProgramData\\chocolatey\\bin\\ffmpeg.exe",
                home + "\\scoop\\shims\\ffmpeg.exe",
                home + "\\AppData\\Local\\Microsoft\\WinGet\\Links\\ffmpeg.exe"
            ];
            for each (var path: String in candidates) {
                var file: File = new File(path);
                if (file.exists) {
                    return file;
                }
            }
            return null;
        }

        /** 動画の結合に ffmpeg を使う設定かどうか */
        public static function get isUseFfmpeg(): Boolean {
            return ConfigManager.getInstance().getItem(CONFIG_USE_FFMPEG) == "true";
        }

        public static function set isUseFfmpeg(value: Boolean): void {
            ConfigManager.getInstance().setItem(CONFIG_USE_FFMPEG, value);
            ConfigManager.getInstance().save();
        }

        /** 設定に応じて、動画の結合に使う ffmpeg を返す。使わないときや見つからないときは null */
        public static function get selectedFfmpeg(): File {
            if (!isUseFfmpeg) {
                return null;
            }
            var ffmpeg: File = findFfmpeg();
            if (ffmpeg == null) {
                LogManager.instance.addLog("ffmpegが見つからないため、標準の方法で動画を結合します");
            }
            return ffmpeg;
        }
    }
}
