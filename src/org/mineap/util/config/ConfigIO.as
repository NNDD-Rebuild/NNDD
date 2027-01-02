package org.mineap.util.config {
    import flash.filesystem.File;
    import flash.filesystem.FileMode;
    import flash.filesystem.FileStream;

    /**
     * 設定ファイルのI/Oを担当します。
     *
     * @author shiraminekeisuke(MineAP)
     *
     */
    public class ConfigIO {

        /**
         * 設定ファイル
         */
        private var _confFile: File = File.applicationStorageDirectory.resolvePath("config.xml");

        /**
         * 設定ファイルの中身
         */
        private var _confXML: XML = <config/>;

        /**
         * 唯一の ConfigUtil オブジェクト
         */
        private static const _configUtil: ConfigIO = new ConfigIO();

        /**
         *
         * @return
         *
         */
        public static function getInstance(): ConfigIO {
            return _configUtil;
        }

        /**
         *
         *
         */
        public function ConfigIO() {
            if (_configUtil != null) {
                throw new ArgumentError("ConfigIOはインスタンス化できません。");
            }
        }

        /**
         * 設定ファイルに name をキーとして value を書き込みます。
         * nameに対応する値が既に設定されている場合は、valueで上書きします。
         * 存在しない場合は name と value のペアを新たに追加します。
         *
         * @param name
         * @param value
         *
         */
        public function setValue(name: String, value: String): void {

            var item: XML = <{name}/>;
            // XML として組み立てず、文字として入れる。「<」などは、書き出すときにエスケープされる
            item.appendChild(value);

            delete this._confXML[name];
            this._confXML.appendChild(item);
        }

        /**
         * 設定ファイルから name に対応する値を探し、返します。
         * nameに対応する値が存在しない場合はnullを返します。
         *
         * @param name
         * @return
         *
         */
        public function getByName(name: String): String {
            var xmlList: XMLList = _confXML.child(name);

            if (xmlList != null && xmlList.length() > 0) {
                if (xmlList[0] != null && xmlList[0] != undefined) {
                    return String(xmlList[0]);
                }
            }

            return null;
        }

        /**
         * 設定ファイル内の要素名の一覧を返します。
         * @return
         *
         */
        public function getNames(): Vector.<String> {
            var keys: Vector.<String> = new Vector.<String>();

            var xmlList: XMLList = _confXML.elements();

            if (xmlList != null && xmlList.length() > 0) {
                var index: int = 0;
                for each(var xml: XML in xmlList) {
                    keys[index] = xml.name();
                    index++;
                }
            }

            return keys;
        }

        /**
         * 設定ファイルを読み込みます。
         *
         * @return
         */
        public function load(): Boolean {

            trace("load");

            if (!this._confFile.exists) {
                // AIR 3.3とAIR 3.4でMacOSXの場合に保存場所が変わった件の対応
                ConfUtil.movePrefToAppSupport();
            }

            if (!this._confFile.exists) {
                return false;
            }

            var xml: XML = read(this._confFile);
            if (xml == null) {
                // 壊れている。壊れたファイルを別名で残して、控えから戻す
                var backFile: File = new File(_confFile.url + ".back");
                xml = read(backFile);
                try {
                    _confFile.copyTo(new File(_confFile.url + ".broken"), true);
                    if (xml != null) {
                        backFile.copyTo(_confFile, true);
                    }
                } catch (error: Error) {
                    trace(error.getStackTrace());
                }
            }

            // 控えも無いときは、初期設定で続ける
            _confXML = (xml != null) ? xml : <config/>;
            return true;

        }

        /** 設定ファイルを読む。読めないときや、設定ファイルの形になっていないときは null を返す */
        private function read(file: File): XML {
            try {
                if (!file.exists) {
                    return null;
                }

                var fileStream: FileStream = new FileStream();
                fileStream.open(file, FileMode.READ);
                var string: String = fileStream.readUTFBytes(file.size);
                fileStream.close();

                // 値の前後の空白を残す
                XML.ignoreWhitespace = false;
                var xml: XML = new XML(string);
                if (xml.nodeKind() == "element") {
                    return xml;
                }
            } catch (error: Error) {
                trace(error.getStackTrace());
            } finally {
                XML.ignoreWhitespace = true;
            }
            return null;
        }

        /**
         * 設定ファイルを保存します。
         *
         */
        public function save(): void {

            var lines: Array = ["<config>"];
            var prettyPrinting: Boolean = XML.prettyPrinting;
            // 整形すると、値の前後の空白が消える
            XML.prettyPrinting = false;
            try {
                for each(var item: XML in _confXML.elements()) {
                    lines.push("  " + item.toXMLString());
                }
            } finally {
                XML.prettyPrinting = prettyPrinting;
            }
            lines.push("</config>");

            try {
                if (read(_confFile) != null) {
                    _confFile.copyTo(new File(_confFile.nativePath + ".back"), true);
                }
            } catch (error: Error) {
                trace(error.getStackTrace());
            }

            // 書き込みの途中で止まっても元の設定が残るように、一時ファイルに書いてから置き換える
            var tempFile: File = new File(_confFile.nativePath + ".temp");
            var fileStream: FileStream = new FileStream();
            fileStream.open(tempFile, FileMode.WRITE);
            fileStream.writeUTFBytes(lines.join("\n"));
            fileStream.close();
            tempFile.moveTo(_confFile, true);
        }

        /**
         * メモリ上で保持している設定ファイル情報をクリアします
         */
        public function clearOnMemory(): void {
            _confXML = <config/>;
        }

        /**
         *
         * @return
         *
         */
        public function get confFileNativePath(): String {
            if (this._confFile != null) {
                return this._confFile.nativePath;
            } else {
                return "not found.";
            }
        }

        /**
         *
         * @return
         *
         */
        public function get confFile(): File {
            if (this._confFile != null) {
                return new File(this._confFile.url);
            } else {
                return null;
            }
        }

    }
}