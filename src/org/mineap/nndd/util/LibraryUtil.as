package org.mineap.nndd.util {
    /**
     *
     * @author shiraminekeisuke
     *
     */
    public class LibraryUtil {
        /**
         *
         *
         */
        public function LibraryUtil() {
        }

        /**
         * LibraryManagerからNNDDオブジェクトを探すためのキーを返します。<br />
         * 動画IDが存在すれば動画IDを、存在しなければ拡張子を除いた動画のタイトルをかえします。
         *
         * @param videoTitle
         * @return
         */
        public static function getVideoKey(videoTitle: String): String {
            var videoId: String = PathMaker.getVideoID(videoTitle);
            if (videoId != null) {
                return videoId;
            }
            if (videoTitle.indexOf("/") != -1) {
                // IDの無い動画は、別のフォルダの同名の動画と区別できるように、パスで見分ける
                return PathMaker.decodeUrl(videoTitle).toLowerCase();
            }
            //拡張子を取り除く
            var index: int = videoTitle.lastIndexOf(".");
            return index != -1 ? videoTitle.substring(0, index) : videoTitle;
        }

    }
}