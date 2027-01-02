package org.mineap.nndd.library.sqlite {
    import flash.data.SQLConnection;
    import flash.data.SQLStatement;
    import flash.errors.SQLError;
    import flash.filesystem.File;

    import org.mineap.nndd.library.sqlite.dao.VersionDao;

    /**
     *
     * @author shiraminekeisuke
     *
     */
    public class DbAccessHelper {
        private static const dbAccessHelper: DbAccessHelper = new DbAccessHelper();

        public static const version: String = "2";

        /** LibraryUtil.getVideoKey() の規則の版。規則を変えたら増やすと、登録済みの動画の鍵が付け直される */
        public static const keyRuleVersion: String = "2";

        private var _connection: SQLConnection;
        private var _stmt: SQLStatement;

        /**
         *
         * @return
         *
         */
        public static function get instance(): DbAccessHelper {
            return dbAccessHelper;
        }

        /**
         *
         *
         */
        public function DbAccessHelper() {
            if (dbAccessHelper != null) {
                throw new ArgumentError("DbAccessHelperはインスタンス化できません。");
            }
        }

        /**
         * 指定されたデータベースへのコネクションを確立します。(同期モード)
         * @param dbFile
         *
         */
        public function connect(dbFile: File): Boolean {

            try {

                this._connection = new SQLConnection();
                // null のときは、メモリー上に空のデータベースを作る
                this._connection.open(dbFile);

                var version: String = VersionDao.instance.selectVersion();

                if (version == null) {
                    this.createTables();
                }

                // 壊れていると、ここで例外になる
                countVideos();

                return this._connection.connected;

            } catch (error: Error) {
                trace(error.getStackTrace());
            }

            return false;

        }

        /** 登録されている動画の数を返します。データベースを読めないときは例外になります */
        public function countVideos(): int {
            var stmt: SQLStatement = new SQLStatement();
            stmt.sqlConnection = this._connection;
            stmt.text = Queries.COUNT_NNDDVIDEO;
            stmt.execute();
            return stmt.getResult().data[0].count;
        }

        /**
         *
         *
         */
        public function disconnect(): void {
            if (this._connection != null) {
                try {
                    this._connection.close();
                } catch (error: Error) {
                    trace(error.getStackTrace());
                }
            }
        }

        /**
         * テーブルを作成します
         *
         */
        public function createTables(): void {

            createNNDDTable();

            createTagTable();

            createNNDDVIDEO_TAGTable();

            createNNDDVIDEO_FILETable();

            createVersionTable();

        }

        /**
         *
         *
         */
        public function createNNDDTable(): void {
            this._stmt = new SQLStatement();
            this._stmt.sqlConnection = this._connection;

            this._stmt.text = Queries.CREATE_TABLE_NNDDVIDEO;
            this._stmt.execute();

            try {
                this._stmt.text = Queries.CREATE_INDEX_KEY_OF_NNDDVIDEO;
                this._stmt.execute();
            } catch (error: SQLError) {
                trace(error.getStackTrace());
            }
        }

        /**
         *
         *
         */
        public function createTagTable(): void {
            this._stmt = new SQLStatement();
            this._stmt.sqlConnection = this._connection;

            this._stmt.text = Queries.CREATE_TABLE_TAG;
            this._stmt.execute();
        }

        /**
         *
         *
         */
        public function createNNDDVIDEO_TAGTable(): void {
            this._stmt = new SQLStatement();
            this._stmt.sqlConnection = this._connection;

            this._stmt.text = Queries.CREATE_TABLE_NNDDVIDEO_TAG;
            this._stmt.execute();
        }

        /**
         *
         *
         */
        public function createNNDDVIDEO_FILETable(): void {
            this._stmt = new SQLStatement();
            this._stmt.sqlConnection = this._connection;

            this._stmt.text = Queries.CREATE_TABLE_FILE;
            this._stmt.execute();
        }

        /**
         *
         *
         */
        public function createVersionTable(): void {
            this._stmt = new SQLStatement();
            this._stmt.sqlConnection = this._connection;

            this._stmt.text = Queries.CREATE_TABLE_VERSION;
            this._stmt.execute();
        }


        /**
         *
         *
         */
        public function dropTables(): void {
            this._stmt = new SQLStatement();
            this._stmt.sqlConnection = this._connection;
            try {
                this._stmt.text = Queries.DROP_NNDDVIDEO_TAG;
                this._stmt.execute();
            } catch (error: SQLError) {
                trace(error.getStackTrace());
            }

            try {
                this._stmt.text = Queries.DROP_TAGSTRING;
                this._stmt.execute();
            } catch (error: SQLError) {
                trace(error.getStackTrace());
            }

            try {
                this._stmt.text = Queries.DROP_INDEX_KEY_OF_NNDDVIDEO;
                this._stmt.execute();
            } catch (error: SQLError) {
                trace(error.getStackTrace());
            }

            try {
                this._stmt.text = Queries.DROP_NNDDVIDEO;
                this._stmt.execute();
            } catch (error: SQLError) {
                trace(error.getStackTrace());
            }

            try {
                this._stmt.text = Queries.DROP_FILE;
                this._stmt.execute();
            } catch (error: SQLError) {
                trace(error.getStackTrace());
            }
        }

        /**
         *
         * @return
         *
         */
        public function get connection(): SQLConnection {
            return this._connection;
        }

    }
}