package org.mineap.nndd {

    import org.mineap.nndd.util.PathMaker;
    import flash.events.EventDispatcher;
    import flash.filesystem.File;
    import flash.filesystem.FileMode;
    import flash.filesystem.FileStream;
    import flash.net.URLLoader;
    import flash.utils.ByteArray;

    import mx.controls.Alert;

    import org.mineap.nndd.model.NNDDVideo;

    /**
     * FileIO.as
     * 主にNNDDに特化した、ローカルのファイルへのアクセスを提供します。
     *
     * Copyright (c) 2008 MAP - MineApplicationProject. All Rights Reserved.
     *
     * @author shiraminekeisuke
     *
     */
    public class FileIO extends EventDispatcher {
        private var fileStream: FileStream;
        private var file: File;
        private var commentLoader: URLLoader;
        private var playListLoader: URLLoader;
        private var logManager: LogManager;

        public static const LIBRARY_LOAD_FAIL: String = "LibraryLoadFail";
        public static const LIBRARY_LOAD_SUCCESS: String = "LibraryLoadSuccess";
        public static const LIBRARY_LOAD_SUCCESS_WITH_VUP: String = "LibraryLoadSuccessWithVup";


        /**
         * コンストラクタ<br>
         *
         */
        public function FileIO(logManager: LogManager = null) {
            fileStream = new FileStream();
            commentLoader = new URLLoader();
            playListLoader = new URLLoader();
            this.logManager = logManager;
        }

        /**
         * 指定されたURLLoaderのdataを、指定されたファイル名でディスクに書き出します。<br>
         * このメソッドはdataをバイナリデータとして書き出します。動画を書き出すために使用してください。<br>
         * @param loader URLLoader
         * @param fileName 保存したいファイル名
         * @param path 保存先のディレクトリまでの絶対パス。<br>
         *             最後は/で終わっている必要があります。
         * @return 保存した動画のフルパスを返します。このフルパスは禁則文字を置き換え済です。
         */
        public function saveVideoByURLLoader(loader: URLLoader, fileName: String, path: String): File {


            fileName = getSafeFileName(fileName);

            if (path.charAt(path.length) != "/") {
                path += "/";
            }

            file = new File(path + fileName);

            if (file.exists) {
                file.moveToTrash();
            }

            fileStream.open(file, FileMode.WRITE);
            fileStream.writeBytes(loader.data);
            fileStream.close();

            return file;

        }

        /**
         * 禁則文字を全角文字に置換した文字列を返します。
         * @param fileName
         * @return
         *
         */
        public static function getSafeFileName(fileName: String): String {

            //禁則文字　/ : ? \ * " % < > | # ;

            while (fileName.indexOf("/") != -1) {
                fileName = fileName.replace(new RegExp("/"), "／");
            }
            while (fileName.indexOf(":") != -1) {
                fileName = fileName.replace(new RegExp(":"), "：");
            }
            while (fileName.indexOf("?") != -1) {
                fileName = fileName.replace(new RegExp("\\?"), "？");
            }
            while (fileName.indexOf("\\") != -1) {
                fileName = fileName.replace(new RegExp("\\\\"), "＼");
            }
            while (fileName.indexOf("*") != -1) {
                fileName = fileName.replace(new RegExp("\\*"), "＊");
            }
            while (fileName.indexOf("\"") != -1) {
                fileName = fileName.replace(new RegExp("\""), "”");
            }
            while (fileName.indexOf("%") != -1) {
                fileName = fileName.replace(new RegExp("%"), "％");
            }
            while (fileName.indexOf("<") != -1) {
                fileName = fileName.replace(new RegExp("<"), "＜");
            }
            while (fileName.indexOf(">") != -1) {
                fileName = fileName.replace(new RegExp(">"), "＞");
            }
            while (fileName.indexOf("|") != -1) {
                fileName = fileName.replace(new RegExp("\\|"), "｜");
            }
            while (fileName.indexOf("#") != -1) {
                fileName = fileName.replace(new RegExp("#"), "＃");
            }
            while (fileName.indexOf(";") != -1) {
                fileName = fileName.replace(new RegExp(";"), "；");
            }

            return fileName;
        }

        /**
         * 指定された文字列を、指定されたファイル名でディスクに書き出します。<br>
         * このメソッドはdataをUTFの文字列として書き出します。<br>
         * @param comment XML
         * @param fileName 保存したいファイル名
         * @param path 保存先のディレクトリまでの絶対パス。<br>
         *             最後は/で終わっている必要があります。
         * @param isAppend 既にファイルがある場合、ファイルを追記して保存するかどうかです。
         * @param maxCount isAppendがtrueの場合、追記後のコメントの最大値を指定します。
         */
        public function saveComment(
            comment: XML,
            fileName: String,
            path: String,
            isAppend: Boolean,
            maxCount: Number
        ): File {
            fileName = getSafeFileName(fileName);

            if (path.charAt(path.length) != "/") {
                path += "/";
            }

            file = new File(path + fileName);

            if (file.exists && isAppend) {
                var saved: Array = new Array();
                var others: Array = new Array();
                var added: Array = new Array();
                this.readComments(file, saved, others);
                for each(var chat: XML in comment.chat) {
                    added.push(chat);
                }
                this.writeComments(file, others, this.mergeComments(saved, added, maxCount));
            } else {
                this.saveXMLSync(file, comment, false);
            }

            return file;
        }

        /**
         * filePathで指定されたファイルのロードを行います。<br>
         * 読み込んだ結果はイベントリスナーを登録してチェックする必要があります。
         * @param filePath
         *
         */
        public function loadComment(filePath: String): XML {
            return loadXMLSync(filePath, true);
        }

        /**
         *
         * @param str
         *
         */
        public function saveHtml(html: String, fileName: String, path: String): File {
            fileName = getSafeFileName(fileName);

            if (path.charAt(path.length) != "/") {
                path += "/";
            }

            file = new File(path + fileName);

            fileStream.open(file, FileMode.WRITE);
            fileStream.writeUTFBytes(html);
            fileStream.close();

            return file;
        }

        /**
         * 指定されたファイルを同期的に読み込み、テキストとして返します。
         *
         * @param filePath
         * @return
         *
         */
        public function loadTextSync(filePath: String): String {

            file = new File(filePath);
            if (!file.exists) {
                return null;
            }

            fileStream.open(file, FileMode.READ);
            var str: String = fileStream.readUTFBytes(file.size);
            fileStream.close();

            return str;
        }

        /**
         * filePathで指定されたファイルをXMLとして開き、指定されたcommentを追加します。
         * @param filePath
         * @param comment
         *
         */
        public function addComment(filePath: String, comment: XML): void {
            file = new File(filePath);
            if (!file.exists) {
                return;
            }
            try {

                var commentXML: XML = this.loadXMLSync(file.nativePath, true);
                commentXML.appendChild(comment);

                this.saveXMLSync(file, commentXML, false);
                logManager.addLog("投稿したコメントをローカルに保存:" + PathMaker.decodeUrl(file.url));

            } catch (error: Error) {
                logManager.addLog("投稿したコメントをローカルに保存できませんでした。:" + file.nativePath + ":" + error);
                Alert.show("投稿したコメントをローカルのコメントXMLに保存できませんでした。" + error, Message.M_ERROR);
            }

        }

        /**
         * 取得したコメントを、通常のコメント (videoName.xml) と投稿者コメント (videoName[Owner].xml) に分けて保存します。
         * @param dir 保存先のフォルダ
         * @param videoName 拡張子を除いた動画のファイル名
         * @param comments 取得したコメント。投稿者コメントは fork="1"
         * @param isAppend 保存済みのコメントを残して追記するかどうか
         * @param maxCount 追記するときの、通常のコメントの最大数。今回取得した分は、これを超えていても残す
         * @return 通常のコメントを保存したファイル
         */
        public function saveComments(
            dir: File,
            videoName: String,
            comments: XML,
            isAppend: Boolean,
            maxCount: Number
        ): File {
            var normal: Array = new Array();
            var owner: Array = new Array();
            for each(var chat: XML in comments.chat) {
                (String(chat.@fork) == "1" ? owner : normal).push(chat);
            }

            var commentFile: File = dir.resolvePath(videoName + ".xml");
            var ownerFile: File = dir.resolvePath(videoName + "[Owner].xml");
            var others: Array = new Array();
            var ownerOthers: Array = new Array();
            var savedChat: Array = new Array();
            var savedOwner: Array = new Array();

            if (isAppend && commentFile.exists) {
                readComments(commentFile, savedChat, others);
                // 投稿者コメントを分けずに保存していた版のファイルから、投稿者コメントを取り除く
                savedChat = savedChat.filter(function (item: XML, index: int, array: Array): Boolean {
                    if (String(item.@fork) == "1") {
                        savedOwner.push(item);
                        return false;
                    }
                    return true;
                });
            }
            normal = mergeComments(savedChat, normal, maxCount);

            if (ownerFile.exists) {
                // 投稿者のフィルタ (ngups) は今の API では取得できないので、追記でなくても残す
                readComments(ownerFile, isAppend ? savedOwner : new Array(), ownerOthers);
            }
            owner = mergeComments(savedOwner, owner, Number.MAX_VALUE);

            writeComments(commentFile, others, normal);
            if (owner.length > 0 || ownerOthers.length > 0) {
                writeComments(ownerFile, ownerOthers, owner);
            } else if (ownerFile.exists) {
                ownerFile.deleteFile();
            }

            return commentFile;
        }

        /** コメントのファイルを読み、chat 要素とそれ以外の要素に分けて、渡された配列に追加する */
        private function readComments(commentFile: File, chats: Array, others: Array): void {
            var xml: XML = this.loadXMLSync(commentFile.url, false);
            if (xml == null) {
                // 壊れたファイルがあるせいで、新しいコメントまで保存できなくなるのを防ぐ。壊れたファイルは別名で残す
                LogManager.instance.addLog("保存済みのコメントを読み込めませんでした:" + commentFile.nativePath);
                commentFile.copyTo(new File(commentFile.url + ".broken"), true);
                return;
            }
            for each(var element: XML in xml.elements()) {
                (element.localName() == "chat" ? chats : others).push(element);
            }
        }

        /**
         * 保存済みのコメントに新しいコメントを加え、古い順に並べて返す。同じコメントは、新しく取得した方を残す。
         * 読み込む側は、最後から順に、表示する件数だけを読む。
         */
        private function mergeComments(saved: Array, added: Array, maxCount: Number): Array {
            var keys: Object = new Object();
            var chat: XML;
            for each(chat in added) {
                keys[chat.@no + ":" + chat.@date] = true;
            }

            var rest: Array = new Array();
            for each(chat in saved) {
                // 以前のファイルには、通常と「かんたんコメント」の区別も、今と同じユーザーIDも無いので、番号と日時で比べる
                var key: String = chat.@no + ":" + chat.@date;
                if (keys[key] == null) {
                    keys[key] = true;
                    rest.push(chat);
                }
            }

            rest = sortComments(rest);
            var room: int = Math.max(0, Math.min(rest.length, maxCount - added.length));
            return sortComments(rest.slice(rest.length - room).concat(added));
        }

        private function sortComments(chats: Array): Array {
            var items: Array = chats.map(function (chat: XML, index: int, array: Array): Object {
                return {date: Number(chat.@date), no: Number(chat.@no), chat: chat};
            });
            items.sortOn(["date", "no"], [Array.NUMERIC, Array.NUMERIC]);
            return items.map(function (item: Object, index: int, array: Array): XML {
                return item.chat;
            });
        }

        private function writeComments(commentFile: File, others: Array, chats: Array): void {
            var lines: Array = ["<packet>"];
            var prettyPrinting: Boolean = XML.prettyPrinting;
            // 整形すると、コメントの前後の空白が消える
            XML.prettyPrinting = false;
            try {
                for each(var element: XML in others.concat(chats)) {
                    lines.push(element.toXMLString());
                }
            } finally {
                XML.prettyPrinting = prettyPrinting;
            }
            lines.push("</packet>");

            // 書き込みに失敗しても保存済みのコメントが残るように、一時ファイルに書いてから置き換える
            var tempFile: File = new File(commentFile.url + ".temp");
            fileStream.open(tempFile, FileMode.WRITE);
            fileStream.writeUTFBytes(lines.join("\n"));
            fileStream.close();
            tempFile.moveTo(commentFile, true);
        }

        /**
         * 同期的にローカルのXMLファイルを開き、XMLオブジェクトにして返します。
         * 壊れているときは、控え (.back) があれば元に戻して、その内容を返します。壊れたファイルは .broken として残します。
         * @param localFilePath
         * @param isIgnoreWhilteSpace 空白ノードを無視するかどうか。
         * @return ファイルが無いときや、読み込めないときは null
         *
         */
        public function loadXMLSync(localFilePath: String, isIgnoreWhilteSpace: Boolean): XML {
            file = new File(localFilePath);
            XML.ignoreWhitespace = isIgnoreWhilteSpace;

            var xml: XML = readXML(file);

            var backFile: File = new File(file.url + ".back");
            if (xml == null && file.exists && backFile.exists) {
                xml = readXML(backFile);
                if (xml != null) {
                    try {
                        file.copyTo(new File(file.url + ".broken"), true);
                        backFile.copyTo(file, true);
                    } catch (error: Error) {
                        trace(error.getStackTrace());
                        LogManager.instance.addLog("壊れたファイルを置き換えられませんでした:" + file.nativePath + ":" + error);
                    }
                    LogManager.instance.addLog("ファイルが壊れていたため、控えから戻しました:" + file.nativePath);
                    Alert.show("次のファイルが壊れていたため、1つ前に保存した内容に戻しました。\n" + file.nativePath, Message.M_MESSAGE);
                }
            }

            return xml;

        }

        /** XMLファイルを読む。XMLとして読めないときは null を返す */
        private function readXML(xmlFile: File): XML {
            if (!xmlFile.exists) {
                return null;
            }

            fileStream.open(xmlFile, FileMode.READ);
            var string: String = fileStream.readUTFBytes(xmlFile.size);
            fileStream.close();

            try {
                var xml: XML = new XML(string);
                // 以前の版は、項目が1つも無いと0バイトのファイルを作るので、それは壊れているとみなさない
                if (xmlFile.size == 0 || xml.nodeKind() == "element") {
                    return xml;
                }
            } catch (error: Error) {
                trace(error);
            }
            return null;
        }

        /**
         * 渡されたXMLを指定されたFileとして保存します。
         * @param file
         * @param xml
         *
         */
        public function saveXMLSync(file: File, xml: XML, backUpEnable: Boolean = true): void {

            // まずは一時ファイルを作ってそちらに保存
            var tempFile: File = new File(file.url + ".temp");

            fileStream.open(tempFile, FileMode.WRITE);
            // String(xml) は、項目が無いと空文字になる
            fileStream.writeUTFBytes(xml.toXMLString());
            fileStream.close();

            if (!file.exists) {
                //存在しないなら何もしない

            } else {
                //すでにファイルが存在するなら

                if (backUpEnable && (file.size == 0 || readXML(file) == null)) {
                    // 壊れた内容で、控えを上書きしない
                    if (file.size > 0) {
                        try {
                            file.copyTo(new File(file.url + ".broken"), true);
                        } catch (error: Error) {
                            trace(error.getStackTrace());
                        }
                    }
                    backUpEnable = false;
                }

                var tempSize: Number = tempFile.size;
                var fileSize: Number = file.size;

                var diff: Number = fileSize - tempSize;
                if (backUpEnable && (diff > fileSize * 0.25 || (tempSize < 100 && fileSize > 100))) {
                    // 一時ファイルと既に保存済みファイルの容量の差が25%以上、もしくは
                    // tempファイルの容量が著しく小さい時
                    // (ただし、fileSizeが既に小さい値の場合は".back2"を作らない)

                    // 元ファイルを".back2"として保存
                    var back2File: File = new File(file.nativePath + ".back2");
                    try {
                        if (file.exists) {
                            file.copyTo(back2File, true);
                        }
                    } catch (error: Error) {
                        logManager.addLog("バックアップファイルの作成に失敗:" + back2File.nativePath + ":" + error);
                        trace(error.getStackTrace());
                    }

                } else {
                    // 変更の差が25%以下の時は何もしない
                }

                // 既に存在するファイルをバックアップに変更
                var newFile: File = new File(file.nativePath + ".back");
                try {
                    if (backUpEnable && file.exists) {
                        file.copyTo(newFile, true);
                    }
                } catch (error: Error) {
                    logManager.addLog("バックアップファイルの作成に失敗:" + newFile.nativePath + ":" + error);
                    trace(error.getStackTrace());
                }

            }

            // 一時ファイルを本ファイルとして保存
            tempFile.copyTo(file, true);
            tempFile.deleteFile();

        }

        /**
         * filePathで指定されたファイル名でプレイリストを作成し、保存します。<br>
         * @param filePath
         * @param playList
         *
         */
        public function savePlayList(filePath: String, videos: Vector.<NNDDVideo>): void {
            file = new File(filePath);
            XML.ignoreWhitespace = true;

            var buffer: String = "";
            for (var i: int = 0; i < videos.length; i++) {
                var video: NNDDVideo = videos[i];
                buffer = buffer + video.getDecodeUrl() + "\n" + "#EXTINF:" + video.time + "," +
                         video.getVideoNameWithVideoID() + "\n";
            }

            fileStream.open(file, FileMode.WRITE);
            fileStream.writeUTFBytes(buffer);
            fileStream.close();

            if (logManager != null) {
                logManager.addLog("プレイリストの保存完了:" + file.nativePath);
            }
        }

        /**
         * 指定されたバイト列を指定されたファイルパスに書き出します。
         *
         * @param fileName 書き出すファイルの名前
         * @param path 書き出すファイルの保存先ディレクトリ
         * @param bytes 書き込むバイト列
         * @param append ファイルを追記モードで開くかどうか。falseの場合は上書きモード。
         * @return 保存したファイルを表現するファイルオブジェクト
         */
        public function saveByteArray(fileName: String, path: String, bytes: ByteArray, append: Boolean = false): File {

            fileName = getSafeFileName(fileName);

            if (path.charAt(path.length) != "/") {
                path += "/";
            }

            file = new File(path + fileName);

            if (append) {
                fileStream.open(file, FileMode.APPEND);
            } else {
                fileStream.open(file, FileMode.WRITE);
            }
            fileStream.writeBytes(bytes, 0, bytes.length);
            fileStream.close();

            if (logManager != null) {
                logManager.addLog("ファイルの保存完了:" + file.nativePath);
            }

            return file;

        }

        /**
         * Fileにリスナーを追加します。<br>
         * FileI/Oの完了などの通知を得たい場合はリスナーを追加してください。
         * @param eventType
         * @param handler
         *
         */
        public function addFileEventListener(eventType: String, handler: Function): void {
            file.addEventListener(eventType, handler);
        }

        /**
         * FileStreamにリスナーを追加します。<br>
         * FileI/Oの完了などの通知を得たい場合はリスナーを追加してください。
         * @param eventType
         * @param handler
         *
         */
        public function addFileStreamEventListener(eventType: String, handler: Function): void {
            fileStream.addEventListener(eventType, handler);
        }

        /**
         * URLLoaderにリスナーを追加します<br>
         * URLLoaderのロード完了などの通知を得たい場合はリスナーを追加してください。
         * @param eventType
         * @param handler
         *
         */
        public function addURLLoaderEventListener(eventType: String, handler: Function): void {
            commentLoader.addEventListener(eventType, handler);
        }

        /**
         * 開かれているファイルストリームを閉じます。
         */
        public function closeFileStream(): void {
            try {
                this.fileStream.close();
            } catch (error: Error) {

            }
        }

    }
}