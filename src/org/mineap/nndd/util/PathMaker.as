package org.mineap.nndd.util {
    import flash.filesystem.File;

    import org.mineap.nicovideo4as.loader.ThumbInfoLoader;
    import org.mineap.nicovideo4as.util.VideoTypeUtil;

    /**
     * PathMaker.as
     * Pathの生成を行います。
     *
     * @author shiraminekeisuke (MineAP)
     *
     */
    public class PathMaker {

        /**
         * URL を読める形に戻す。「%」と「#」だけは %25 と %23 のまま残す。
         * 戻してしまうと、File が「%」や「#」から後ろを切り捨て、もう一度戻したときに例外になるため。
         * 何度通しても結果は変わらない。画面に出す名前には decodeForDisplay() を使う。
         */
        public static function decodeUrl(url: String): String {
            return decodeForDisplay(url).replace(/%/g, "%25").replace(/#/g, "%23");
        }

        /** URL やその一部を、画面に出すために完全に戻す。URL として読めないときは、そのまま返す */
        public static function decodeForDisplay(url: String): String {
            try {
                return decodeURIComponent(url);
            } catch (error: URIError) {
                trace(error);
            }
            return url;
        }

        /**
         * コンストラクタ
         *
         */
        public function PathMaker() {
            /* 何もしない */
        }

        /**
         * 渡された動画のパスから通常コメント用のxmlファイルのパスを生成し、返します。
         *
         * 注意：返されたパスが存在するとは限りません。
         *
         * @param videoPath
         * @param search デフォルトのパス生成方法でファイルが見つからない時に、ディレクトリを探索するかどうかを指定します。
         * @return
         *
         */
        public static function createNomalCommentPathByVideoPath(videoPath: String, search: Boolean = false): String {

            var defFilePath: String = videoPath.substring(0, videoPath.lastIndexOf(".")) + ".xml";

            try {

                try {
                    //従来通りの方法で作ったファイルがあるならそれを返す
                    if (!search || (new File(defFilePath)).exists) {
                        return defFilePath;
                    }
                } catch (error: Error) {
                    trace(error);
                }

                var rootDir: File = new File(videoPath.substring(0, videoPath.lastIndexOf("/")));
                if (!rootDir.exists) {
                    //そんなディレクトリ存在しない。とりあえず従来の方法で生成したコメントのパスを返す。
                    return videoPath.substring(0, videoPath.lastIndexOf(".")) + ".xml";
                }

                //videoPathからVideoIDを抽出
                var videoID: String = getVideoID(videoPath);
                if (videoID == null) {
                    //動画IDがついてないので従来の方法で生成したコメントパスを返す。
                    return videoPath.substring(0, videoPath.lastIndexOf(".")) + ".xml";
                }

                //指定されたファイルがあるディレクトリから対応するコメントファイルを探す
                var fileArray: Array = rootDir.getDirectoryListing();
                var pattern: RegExp = new RegExp(".*[^(Owner)&^(ThumbInfo)]\\.xml");
                for each(var tempFile: File in fileArray) {
                    var tempPath: String = decodeUrl(tempFile.url).substring(decodeUrl(tempFile.url)
                                                                                          .lastIndexOf("/") + 1);
                    var array: Array = tempPath.match(pattern);
                    if (array != null && array.length >= 1) {
                        if ((array[array.length - 1] as String).indexOf(videoID) != -1) {
                            return decodeUrl(tempFile.url);
                        }
                    }
                }
            } catch (error: Error) {
                trace(error);
            }

            //見つからなかったら従来の方法で生成したコメントパスを返す。
            return defFilePath;
        }

        /**
         * 渡された動画のパスから投稿者コメント用のxmlファイルのパスを生成し、返します。
         *
         * 注意：返されたパスが存在するとは限りません。
         *
         * @param videoPath
         * @param search デフォルトのパス生成方法でファイルが見つからない時に、ディレクトリを探索するかどうかを指定します。
         * @return
         *
         */
        public static function createOwnerCommentPathByVideoPath(videoPath: String, search: Boolean = false): String {

            var defFilePath: String = videoPath.substring(0, videoPath.lastIndexOf(".")) + "[Owner].xml";

            try {

                try {
                    //従来通りの方法で作ったファイルがあるならそれを返す
                    if (!search || (new File(defFilePath)).exists) {
                        return defFilePath;
                    }
                } catch (error: Error) {
                    trace(error);
                }

                var rootDir: File = new File(videoPath.substring(0, videoPath.lastIndexOf("/")));
                if (!rootDir.exists) {
                    //そんなディレクトリ存在しない。とりあえず従来の方法で生成したコメントのパスを返す。
                    return videoPath.substring(0, videoPath.lastIndexOf(".")) + "[Owner].xml";
                }

                //videoPathからVideoIDを抽出
                var videoID: String = getVideoID(videoPath);
                if (videoID == null) {
                    //動画IDがついてないので従来の方法で生成したコメントパスを返す。
                    return videoPath.substring(0, videoPath.lastIndexOf(".")) + "[Owner].xml";
                }

                //指定されたファイルがあるディレクトリから対応するコメントファイルを探す
                var fileArray: Array = rootDir.getDirectoryListing();
                var pattern: RegExp = new RegExp(".*\\[Owner]\\.xml");
                for each(var tempFile: File in fileArray) {
                    var tempPath: String = decodeUrl(tempFile.url).substring(decodeUrl(tempFile.url)
                                                                                          .lastIndexOf("/"));
                    var array: Array = tempPath.match(pattern);
                    if (array != null && array.length >= 1) {
                        if ((array[array.length - 1] as String).indexOf(videoID) != -1) {
                            return decodeUrl(tempFile.url);
                        }
                    }
                }
            } catch (error: Error) {
                trace(error);
            }

            //見つからなかったら従来の方法で生成したコメントパスを返す。
            return defFilePath;
        }

        /**
         * 渡された動画のパスからサムネイル情報用のxmlファイルのパスを生成し、返します。
         *
         * 注意：返されたパスが存在するとは限りません。
         *
         * @param videoPath
         * @param search デフォルトのパス生成方法でファイルが見つからない時に、ディレクトリを探索するかどうかを指定します。
         * @return
         *
         */
        public static function createThmbInfoPathByVideoPath(videoPath: String, search: Boolean = false): String {

            var defFilePath: String = videoPath.substring(0, videoPath.lastIndexOf(".")) + "[ThumbInfo].xml";

            try {

                try {
                    //従来通りの方法で作ったファイルがあるならそれを返す
                    if (!search || (new File(defFilePath)).exists) {
                        return defFilePath;
                    }
                } catch (error: Error) {
                    trace(error);
                }

                var rootDir: File = new File(videoPath.substring(0, videoPath.lastIndexOf("/")));
                if (!rootDir.exists) {
                    //そんなディレクトリ存在しない。とりあえず従来の方法で生成したコメントのパスを返す。
                    return videoPath.substring(0, videoPath.lastIndexOf(".")) + "[ThumbInfo].xml";
                }

                //videoPathからVideoIDを抽出
                var videoID: String = getVideoID(videoPath);
                if (videoID == null) {
                    //動画IDがついてないので従来の方法で生成したコメントパスを返す。
                    return videoPath.substring(0, videoPath.lastIndexOf(".")) + "[ThumbInfo].xml";
                }

                //指定されたファイルがあるディレクトリから対応するコメントファイルを探す
                var fileArray: Array = rootDir.getDirectoryListing();
                var pattern: RegExp = new RegExp(".*\\[ThumbInfo]\\.xml");
                for each(var tempFile: File in fileArray) {
                    var tempPath: String = decodeUrl(tempFile.url).substring(decodeUrl(tempFile.url)
                                                                                          .lastIndexOf("/"));
                    var array: Array = tempPath.match(pattern);
                    if (array != null && array.length >= 1) {
                        if ((array[array.length - 1] as String).indexOf(videoID) != -1) {
                            return decodeUrl(tempFile.url);
                        }
                    }
                }

            } catch (error: Error) {
                trace(error);
            }

            //見つからなかったら従来の方法で生成したコメントパスを返す。
            return defFilePath;
        }

        /**
         * 渡された動画のパスから市場情報用のhtmlファイルのパスを生成し、返します。
         *
         * 注意：返されたパスが存在するとは限りません。
         *
         * @param videoPath
         * @param search デフォルトのパス生成方法でファイルが見つからない時に、ディレクトリを探索するかどうかを指定します。
         * @return
         *
         */
        public static function createNicoIchibaInfoPathByVideoPath(videoPath: String, search: Boolean = false): String {

            var defFilePath: String = videoPath.substring(0, videoPath.lastIndexOf(".")) + "[IchibaInfo].html";

            try {

                try {
                    //従来通りの方法で作ったファイルがあるならそれを返す
                    if (!search || (new File(defFilePath)).exists) {
                        return defFilePath;
                    }
                } catch (error: Error) {
                    trace(error);
                }

                var rootDir: File = new File(videoPath.substring(0, videoPath.lastIndexOf("/")));
                if (!rootDir.exists) {
                    //そんなディレクトリ存在しない。とりあえず従来の方法で生成したコメントのパスを返す。
                    return videoPath.substring(0, videoPath.lastIndexOf(".")) + "[IchibaInfo].html";
                }

                //videoPathからVideoIDを抽出
                var videoID: String = getVideoID(videoPath);
                if (videoID == null) {
                    //動画IDがついてないので従来の方法で生成したコメントパスを返す。
                    return videoPath.substring(0, videoPath.lastIndexOf(".")) + "[IchibaInfo].html";
                }

                //指定されたファイルがあるディレクトリから対応するコメントファイルを探す
                var fileArray: Array = rootDir.getDirectoryListing();
                var pattern: RegExp = new RegExp(".*\\[IchibaInfo]\\.html");
                for each(var tempFile: File in fileArray) {
                    var tempPath: String = decodeUrl(tempFile.url).substring(decodeUrl(tempFile.url)
                                                                                          .lastIndexOf("/"));
                    var array: Array = tempPath.match(pattern);
                    if (array != null && array.length >= 1) {
                        if ((array[array.length - 1] as String).indexOf(videoID) != -1) {
                            return decodeUrl(tempFile.url);
                        }
                    }
                }
            } catch (error: Error) {
                trace(error);
            }
            //見つからなかったら従来の方法で生成したコメントパスを返す。
            return defFilePath;
        }

        /**
         * 指定された動画と関係すると思われるニコ割動画の一覧を返します。
         *
         * @param videoPath
         * @return
         *
         */
        public static function seachNicowariPathByVideoPath(videoPath: String): Vector.<File> {
            var vector: Vector.<File> = new Vector.<File>();

            if (videoPath != null) {

                var videoId: String = PathMaker.getVideoID(videoPath);

                var videoFile: File = new File(videoPath);

                if (videoFile.parent != null) {
                    var dir: File = videoFile.parent;
                    var files: Array = dir.getDirectoryListing();

                    for each(var file: File in files) {
                        var extension: String = file.extension;
                        if (extension != null && extension.toUpperCase() == "SWF") {
                            if (file.name.indexOf(videoId) != -1) {
                                vector.push(file);
                            }
                        }
                    }
                }

            }
            return vector;

        }

        /**
         * 渡された動画のパスとニコ割動画のIDからニコ割動画のパスを生成し、返します。
         * nicowariVideoIDが設定されていない場合は、最初に発見したvideoPathに対応するニコ割を返します。
         *
         * 注意：返されたパスが存在するとは限りません。
         *
         * @param videoPath
         * @param nicowariVideoID
         * @param search デフォルトのパス生成方法でファイルが見つからない時に、ディレクトリを探索するかどうかを指定します。
         * @return
         *
         */
        public static function createNicowariPathByVideoPathAndNicowariVideoID(
            videoPath: String,
            nicowariVideoID: String = "nm\\d+",
            search: Boolean = false
        ): String {

            var defFilePath: String = videoPath.substring(0, videoPath.lastIndexOf(".")) + "[Nicowari][" +
                                      nicowariVideoID + "].swf";

            try {

                try {
                    //従来通りの方法で作ったファイルがあるならそれを返す
                    if (!search || (new File(defFilePath)).exists) {
                        return defFilePath;
                    }
                } catch (error: Error) {
                    trace(error);
                }

                var rootDir: File = new File(videoPath.substring(0, videoPath.lastIndexOf("/")));
                if (!rootDir.exists) {
                    //そんなディレクトリ存在しない。とりあえず従来の方法で生成したコメントのパスを返す。
                    return videoPath.substring(0, videoPath.lastIndexOf(".")) + "[Nicowari][" + nicowariVideoID +
                           "].swf";
                }

                //videoPathからVideoIDを抽出
                var videoID: String = getVideoID(videoPath);
                if (videoID == null) {
                    //動画IDがついてないので従来の方法で生成したコメントパスを返す。
                    return videoPath.substring(0, videoPath.lastIndexOf(".")) + "[Nicowari][" + nicowariVideoID +
                           "].swf";
                }

                //指定されたファイルがあるディレクトリから対応するコメントファイルを探す
                var fileArray: Array = rootDir.getDirectoryListing();
                var pattern: RegExp = new RegExp(".*\\[Nicowari]\\[" + nicowariVideoID + "]\\.swf");
                for each(var tempFile: File in fileArray) {
                    var tempPath: String = decodeUrl(tempFile.url).substring(decodeUrl(tempFile.url)
                                                                                          .lastIndexOf("/"));
                    var array: Array = tempPath.match(pattern);
                    if (array != null && array.length >= 1) {
                        if ((array[array.length - 1] as String).indexOf(videoID) != -1) {
                            return decodeUrl(tempFile.url);
                        }
                    }
                }
            } catch (error: Error) {
                trace(error);
            }
            //見つからなかったら従来の方法で生成したコメントパスを返す。
            return defFilePath;

        }

        /**
         * 渡された動画のパスからサムネイル画像(JPEGファイル)のパスを生成し、返します。
         *
         * 注意：返されたパスが存在するとは限りません。
         *
         * @param videoPath
         * @param search デフォルトのパス生成方法でファイルが見つからない時に、ディレクトリを探索するかどうかを指定します。
         * @return
         *
         */
        public static function createThumbImgFilePath(videoPath: String, search: Boolean = false): String {

            var defFilePath: String = videoPath.substring(0, videoPath.lastIndexOf(".")) + "[ThumbImg].jpeg";

            try {

                try {
                    //従来通りの方法で作ったファイルがあるならそれを返す
                    if (!search || (new File(defFilePath)).exists) {
                        return defFilePath;
                    }
                } catch (error: Error) {
                    trace(error);
                }

                var rootDir: File = new File(videoPath.substring(0, videoPath.lastIndexOf("/")));
                if (!rootDir.exists) {
                    //そんなディレクトリ存在しない。とりあえず従来の方法で生成したコメントのパスを返す。
                    return videoPath.substring(0, videoPath.lastIndexOf(".")) + "[ThumbImg].jpeg";
                }

                //videoPathからVideoIDを抽出
                var videoID: String = getVideoID(videoPath);
                if (videoID == null) {
                    //動画IDがついてないので従来の方法で生成したコメントパスを返す。
                    return videoPath.substring(0, videoPath.lastIndexOf(".")) + "[ThumbImg].jpeg";
                }

                //指定されたファイルがあるディレクトリから対応するコメントファイルを探す
                var fileArray: Array = rootDir.getDirectoryListing();
                var pattern: RegExp = new RegExp(".*\\[ThumbImg]\\.jpeg");
                for each(var tempFile: File in fileArray) {
                    var tempPath: String = decodeUrl(tempFile.url).substring(decodeUrl(tempFile.url)
                                                                                          .lastIndexOf("/"));
                    var array: Array = tempPath.match(pattern);
                    if (array != null && array.length >= 1) {
                        if ((array[array.length - 1] as String).indexOf(videoID) != -1) {
                            return decodeUrl(tempFile.url);
                        }
                    }
                }

            } catch (error: Error) {
                trace(error);
            }

            //見つからなかったら従来の方法で生成したコメントパスを返す。
            return defFilePath;

        }


        /**
         * 引数で指定されたVideoPathから動画のタイトルを取得します。
         * VideoPathはURLで指定します。
         *
         * @param videoPath
         * @return
         *
         */
        public static function getVideoName(videoPath: String): String {
            videoPath = decodeForDisplay(videoPath);
            var videoName: String = "";
            var lastIndex: int = videoPath.lastIndexOf(" - [");
            if (lastIndex != -1) {
                videoName = videoPath.substring(videoPath.lastIndexOf("/") + 1, lastIndex);
            } else {
                lastIndex = videoPath.lastIndexOf("- [");
                if (lastIndex != -1) {
                    videoName = videoPath.substring(videoPath.lastIndexOf("/") + 1, lastIndex);
                } else {
                    lastIndex = videoPath.lastIndexOf(".");
                    videoName = videoPath.substring(videoPath.lastIndexOf("/") + 1, lastIndex);
                }
            }
            return videoName;
        }

        /**
         * 引数で指定されたvideoPathからファイル名を取得し、返します。ファイル名には動画IDが含まれます。
         *
         * @param videoPath
         * @return
         *
         */
        public static function getVideoNameWithVideoID(videoPath: String): String {
            videoPath = decodeUrl(videoPath);
            var fileName: String = videoPath.substring(videoPath.lastIndexOf("/") + 1);

            return fileName;
        }

        /**
         * 渡された動画のタイトルから動画IDを抽出します。
         * @param videoTitle
         * @return 動画ID。存在しない場合はnull。
         *
         */
        public static function getVideoID(videoTitle: String): String {
            if (videoTitle == null) {
                return null;
            }

            //videoPathからVideoIDを抽出
            var pattern: RegExp = new RegExp(VideoTypeUtil.VIDEO_ID_SEARCH_PATTERN_STRING, "ig");
            if (videoTitle.indexOf("http") != 0) {
                // 「旅行 2024」のような題名の数字を動画IDと間違えないよう、数字だけのIDは [1173108780] の形か、それだけのときに限る
                pattern = new RegExp(VideoTypeUtil.VIDEO_ID_WITHOUT_NUMONLY_SEARCH_PATTERN_STRING +
                                     "|\\[\\d{10,}\\]|^/?(\\d{3,}|\\d{10,}\\.[a-z0-9]+)$", "ig");
            }

            var array: Array = videoTitle.substring(videoTitle.lastIndexOf("/") + 1).match(pattern);
            if (array != null && array.length >= 1) {
                return String(array[array.length - 1]).replace(/^\[|\]$|\.[a-z0-9]+$/ig, "");
            }
            return null;
        }

        /**
         * 拡張子を取得します。
         *
         * @return
         *
         */
        public static function getExtension(url: String): String {
            if (url.indexOf("%") != -1) {
                url = decodeUrl(url);
            }

            var pattern: RegExp = new RegExp("\\.[A-Za-z0-9]+", "ig");
            var array: Array = url.substring(url.lastIndexOf("/")).match(pattern);
            var extension: String = "";
            if (array.length >= 1) {
                return extension = array[array.length - 1];
            } else {
                return null;
            }
        }

        /**
         * サムネイル画像を調べるためのURL(getthumbinfo API)を返します。画像そのもののURLではありません。
         *
         * 画像のURLは動画IDから組み立てられないため、表示するときに ThumbImage が実際のURLを調べます。
         * @param videoId
         */
        public static function getThumbImgUrl(videoId: String): String {

            videoId = getVideoID(videoId);

            if (videoId == null) {
                return null;
            }

            return ThumbInfoLoader.NICO_VIDEO_THUMB_INFO_GET_API + videoId;

        }


    }
}