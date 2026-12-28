package org.mineap.nndd.ranking {
    import flash.events.Event;
    import flash.events.EventDispatcher;
    import flash.events.IOErrorEvent;
    import flash.filesystem.File;

    import mx.collections.ArrayCollection;

    import org.mineap.nicovideo4as.analyzer.ThumbInfoAnalyzer;
    import org.mineap.nicovideo4as.loader.ThumbInfoLoader;
    import org.mineap.nndd.FileIO;
    import org.mineap.nndd.Message;
    import org.mineap.nndd.library.ILibraryManager;
    import org.mineap.nndd.library.LibraryManagerBuilder;
    import org.mineap.nndd.model.NNDDVideo;
    import org.mineap.nndd.util.DateUtil;
    import org.mineap.nndd.util.NumberUtil;
    import org.mineap.nndd.util.PathMaker;

    /**
     *
     * RankingListの
     *
     * @author shiraminekeisuke
     *
     */
    public class RankingListBuilder extends EventDispatcher {

        private static const CATEGORY_LIST_FILE_NAME: String = "CategoryList.json";

        private static const CATEGORY_VERSION: String = "20210316";

        /**
         *
         *
         */
        public function RankingListBuilder() {
        }

        /**
         *
         * @param videoId
         * @param arrayCollection
         * @param index
         *
         */
        private function getThumbInfoAsync(videoId: String, arrayCollection: ArrayCollection, index: int): void {
            var thumbInfoLoader: ThumbInfoLoader = new ThumbInfoLoader();

            thumbInfoLoader.addEventListener(IOErrorEvent.IO_ERROR, function (event: Event): void {
                if (arrayCollection == null) {
                    return;
                }

                var videoStatus: String = "サムネイル情報の取得に失敗";

                if (arrayCollection.length > index &&
                    arrayCollection[index].dataGridColumn_nicoVideoUrl.indexOf(videoId) != -1) {
                    arrayCollection.setItemAt({
                                                  dataGridColumn_preview: arrayCollection[index].dataGridColumn_preview,
                                                  dataGridColumn_ranking: arrayCollection[index].dataGridColumn_ranking,
                                                  dataGridColumn_videoName: arrayCollection[index].dataGridColumn_videoName,
                                                  dataGridColumn_videoInfo: videoStatus,
                                                  dataGridColumn_condition: arrayCollection[index].dataGridColumn_condition,
                                                  dataGridColumn_downloadedItemUrl: arrayCollection[index].dataGridColumn_downloadedItemUrl,
                                                  dataGridColumn_nicoVideoUrl: arrayCollection[index].dataGridColumn_nicoVideoUrl
                                              }, index);
                }

            });

            thumbInfoLoader.addEventListener(Event.COMPLETE, function (event: Event): void {

                if (arrayCollection == null) {
                    return;
                }

                var loader: ThumbInfoLoader = (event.currentTarget as ThumbInfoLoader);

                var videoStatus: String = "";
                var thumbInfoAnalyzer: ThumbInfoAnalyzer = null;
                try {
                    thumbInfoAnalyzer = new ThumbInfoAnalyzer(new XML(loader.data));
                } catch (error: Error) {
                    trace(error);
                }

                if (thumbInfoAnalyzer == null) {
                    videoStatus = "サムネイル情報の取得に失敗";
                } else if (thumbInfoAnalyzer.errorCode != null) {
                    videoStatus = Message.L_VIDEO_DELETED;
                } else {
                    videoStatus = "再生:" + NumberUtil.addComma(String(thumbInfoAnalyzer.viewCounter)) + " コメント:" +
                                  NumberUtil.addComma(String(thumbInfoAnalyzer.commentNum)) + "\nマイリスト:" +
                                  NumberUtil.addComma(String(thumbInfoAnalyzer.myListNum)) + "\n" +
                                  thumbInfoAnalyzer.lastResBody;
                }

                if (arrayCollection.length > index &&
                    arrayCollection[index].dataGridColumn_nicoVideoUrl.indexOf(videoId) != -1) {
                    arrayCollection.setItemAt({
                                                  dataGridColumn_preview: arrayCollection[index].dataGridColumn_preview,
                                                  dataGridColumn_ranking: arrayCollection[index].dataGridColumn_ranking,
                                                  dataGridColumn_videoName: arrayCollection[index].dataGridColumn_videoName,
                                                  dataGridColumn_videoInfo: videoStatus,
                                                  dataGridColumn_condition: arrayCollection[index].dataGridColumn_condition,
                                                  dataGridColumn_downloadedItemUrl: arrayCollection[index].dataGridColumn_downloadedItemUrl,
                                                  dataGridColumn_nicoVideoUrl: arrayCollection[index].dataGridColumn_nicoVideoUrl
                                              }, index);
                }
            });

            thumbInfoLoader.getThumbInfo(videoId);

        }

        /**
         * nvapi JSON レスポンスからランキング一覧を生成します。
         * NNDD-RE RankingClient.fetchViaNvapi() 相当の処理。
         */
        public function getRankingArrayCollectionFromJson(jsonStr: String): ArrayCollection {
            var arrayCollection: ArrayCollection = new ArrayCollection();

            var json: Object;
            try {
                json = JSON.parse(jsonStr);
            } catch (e: Error) {
                return arrayCollection;
            }

            var items: Array = json.data ? json.data.items as Array : null;
            if (items == null) {
                return arrayCollection;
            }

            return createArrayCollection(items);
        }

        /**
         * 新着動画ページ(HTML)から一覧を生成します。
         * 新着のRSS配信は廃止され、rss=2.0 を付けてもHTMLが返ります。ページに埋め込まれたJSONを使います。
         *
         * @param html
         * @return
         * @throws Error 動画の一覧が見つからないとき
         */
        public function getNewArrivalArrayCollectionFromHtml(html: String): ArrayCollection {
            const START: String = '<meta name="server-response" content="';

            var start: int = html.indexOf(START);
            var end: int = start < 0 ? -1 : html.indexOf('"', start + START.length);
            if (end < 0) {
                throw new Error("新着動画ページの形式が想定と異なります。");
            }

            // &amp; は二重に復号しないように最後に戻す
            var jsonStr: String = html.substring(start + START.length, end)
                .replace(/&quot;/g, "\"").replace(/&#0?39;|&#x27;/gi, "'")
                .replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&amp;/g, "&");

            var json: Object = JSON.parse(jsonStr);
            var response: Object = json.data != null ? json.data.response : null;
            var newArrival: Object = response != null ? response["$getNewArrivalVideos"] : null;
            var items: Array = newArrival != null && newArrival.data != null ? newArrival.data.items as Array : null;
            if (items == null) {
                throw new Error("新着動画ページに動画の一覧が見つかりません。");
            }

            return createArrayCollection(items);
        }

        private function createArrayCollection(items: Array): ArrayCollection {
            var arrayCollection: ArrayCollection = new ArrayCollection();

            var index: int = 0;
            for each (var item: Object in items) {
                var ranking: int = ++index;
                var videoId: String = item.id;
                var title: String = item.title;

                var thumbImgUrl: String = "";
                if (item.thumbnail) {
                    thumbImgUrl = item.thumbnail.middleUrl || item.thumbnail.url || "";
                }

                var duration: int = item.duration ? int(item.duration) : 0;
                var minutes: int = Math.floor(duration / 60);
                var seconds: int = duration % 60;
                var lengthStr: String = "    再生時間 " + minutes + ":" + (seconds < 10 ? "0" : "") + seconds;
                var dateStr: String = "    投稿日時 " + DateUtil.formatIsoDate(item.registeredAt);

                var nicoVideoUrl: String = "https://www.nicovideo.jp/watch/" + videoId;

                var libraryManager: ILibraryManager = LibraryManagerBuilder.instance.libraryManager;
                var nnddVideo: NNDDVideo = libraryManager.isExistByVideoId(videoId);
                var condition: String = "";
                var downloadedItemUrl: String = "";
                if (nnddVideo != null) {
                    condition = "動画保存済み\n右クリックから再生できます。";
                    downloadedItemUrl = nnddVideo.getDecodeUrl();
                }

                arrayCollection.addItem({
                    dataGridColumn_preview: thumbImgUrl,
                    dataGridColumn_ranking: ranking,
                    dataGridColumn_videoName: title + "\n" + lengthStr + "\n" + dateStr,
                    dataGridColumn_videoInfo: "...取得中",
                    dataGridColumn_condition: condition,
                    dataGridColumn_downloadedItemUrl: downloadedItemUrl,
                    dataGridColumn_nicoVideoUrl: nicoVideoUrl
                });

                getThumbInfoAsync(videoId, arrayCollection, arrayCollection.length - 1);
            }

            return arrayCollection;
        }

        /**
         * カテゴリの一覧を返します。
         *
         * @return
         *      Array<{
         *
         *      }>
         *
         */
        public static function getCategoryList(): Array {
            var catList: Array = [];

            var file: File = File.applicationStorageDirectory.resolvePath(CATEGORY_LIST_FILE_NAME);

            var defCategoryList: File = File.applicationDirectory.resolvePath(CATEGORY_LIST_FILE_NAME);
            if (!file.exists) {
                defCategoryList.copyTo(file);
            }

            var fileIO: FileIO = new FileIO();
            var categoryList: Object = JSON.parse(fileIO.loadTextSync(file.nativePath));

            var isVersionMismatch: Boolean = categoryList.version != null && categoryList.version !== CATEGORY_VERSION;
            var isEmptyCategoryList: Boolean = categoryList.category_list == null || categoryList.category_list.length == 0;

            if (isVersionMismatch || isEmptyCategoryList) {
                // カテゴリバージョンが違う、またはカテゴリ一覧が空ならバックアップして強制的に上書き
                // (キャッシュされたユーザー領域のファイルが空リストのまま残っていると、
                //  アプリ本体を更新してもランキングのカテゴリ選択が復旧しないため)
                file.copyTo(File.applicationStorageDirectory.resolvePath(CATEGORY_LIST_FILE_NAME + ".back"), true);
                file.deleteFile();
                defCategoryList.copyTo(file, true);
                categoryList = JSON.parse(fileIO.loadTextSync(file.nativePath));
            }

            for each(var category: Object in categoryList.category_list) {
                catList.push({ title: category.name, suffix: category.id });
            }

            return catList;
        }

    }
}