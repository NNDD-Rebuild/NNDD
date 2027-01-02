package org.mineap.nndd {
    import flash.events.ErrorEvent;
    import flash.events.Event;
    import flash.events.EventDispatcher;
    import flash.events.HTTPStatusEvent;
    import flash.events.IOErrorEvent;
    import flash.events.SecurityErrorEvent;
    import flash.net.URLLoader;

    import mx.collections.ArrayCollection;

    import org.mineap.nicovideo4as.analyzer.SearchResultAnalyzer;
    import org.mineap.nicovideo4as.loader.api.ApiNvSearchAccess;
    import org.mineap.nicovideo4as.loader.api.ApiSearchAccess;
    import org.mineap.nicovideo4as.model.search.SearchResultItem;
    import org.mineap.nicovideo4as.model.search.SearchType;
    import org.mineap.nndd.library.LibraryManagerBuilder;
    import org.mineap.nndd.model.NNDDSearchSortType;
    import org.mineap.nndd.model.NNDDVideo;
    import org.mineap.nndd.util.NumberUtil;

    /**
     *
     * @author shiraminekeisuke
     *
     */
    public class NNDDSearchListRenewer extends EventDispatcher {

        public static const RENEW_SUCCESS: String = "RenewSuccess";
        public static const RENEW_FAIL: String = "RenewFail";


        private var _searchLoader: ApiSearchAccess = new ApiSearchAccess();

        private var _nvSearchLoader: ApiNvSearchAccess = new ApiNvSearchAccess();

        /** 代替の検索API(nvapi)を使っているか */
        private var _isFallback: Boolean = false;

        private var _word: String;

        private var _sort: int = 0;

        private var _order: int = 0;

        private var _page: int = 1;

        private var _searchType: SearchType = SearchType.SEARCH;

        private var _result: SearchResultAnalyzer;

        public function NNDDSearchListRenewer() {
        }


        public function renew(
            word: String,
            searchType: SearchType,
            sort: int,
            order: int,
            page: int
        ): void {

            LogManager.instance.addLog("検索を開始します(word:" + word + ", sort:" + sort + ", order:" + order + ", page:" +
                                       page + ")");

            this._word = word;
            this._sort = sort;
            this._order = order;
            this._page = page;
            this._searchType = searchType;

            // 検索APIはログイン不要。ログイン処理の失敗で検索まで止まらないよう、直接アクセスする
            addLoaderListeners(this._searchLoader, searchFailEventHandler);

            LogManager.instance.addLog("検索APIへアクセス中...");

            this._searchLoader.search(
                _searchType,
                _word,
                _page,
                NNDDSearchSortType.convertSortTypeNumToN4A(this._sort),
                NNDDSearchSortType.convertSortOrderTypeNumToN4A(this._order)
            );
        }

        private function addLoaderListeners(loader: URLLoader, failHandler: Function): void {
            loader.addEventListener(Event.COMPLETE, loadCompleteEventHandler);
            loader.addEventListener(HTTPStatusEvent.HTTP_RESPONSE_STATUS, httpResponseStatusEventHandler);
            loader.addEventListener(IOErrorEvent.IO_ERROR, failHandler);
            loader.addEventListener(SecurityErrorEvent.SECURITY_ERROR, failHandler);
        }

        private function httpResponseStatusEventHandler(event: HTTPStatusEvent): void {
            trace(event);
            LogManager.instance.addLog("\t\t" + event.type + ", status=" + event.status);
        }

        /**
         * 検索API(スナップショット検索)に接続できなかったとき、nvapi で検索し直す。
         * スナップショット検索のサーバーは対応する暗号化方式が少なく、環境によっては接続できないため。
         */
        private function searchFailEventHandler(event: ErrorEvent): void {
            LogManager.instance.addLog("検索APIへのアクセスに失敗:" + event);

            if (this._page > ApiNvSearchAccess.MAX_PAGE) {
                failEventHandler(event);
                return;
            }

            LogManager.instance.addLog("代替の検索APIへアクセス中...");

            this._isFallback = true;
            addLoaderListeners(this._nvSearchLoader, failEventHandler);
            this._nvSearchLoader.search(
                _searchType,
                _word,
                _page,
                NNDDSearchSortType.convertSortTypeNumToN4A(this._sort),
                NNDDSearchSortType.convertSortOrderTypeNumToN4A(this._order)
            );
        }

        private function loadCompleteEventHandler(event: Event): void {

            try {

                _result = new SearchResultAnalyzer(String((event.currentTarget as URLLoader).data));

            } catch (error: Error) {
                LogManager.instance.addLog("検索失敗:" + error);
                trace(error);
                close();
                dispatchEvent(new ErrorEvent(RENEW_FAIL, false, false, error.message));
                return;
            }

            LogManager.instance.addLog("検索完了");
            close();
            dispatchEvent(new Event(RENEW_SUCCESS));

        }

        private function failEventHandler(event: ErrorEvent): void {
            LogManager.instance.addLog("検索失敗:" + event);
            trace(event);
            close();
            dispatchEvent(new ErrorEvent(RENEW_FAIL, false, false, event.text));
        }

        public function close(): void {
            try {
                this._nvSearchLoader.close();
            } catch (error: Error) {
                error.getStackTrace();
            }

            try {
                this._searchLoader.close();
            } catch (error: Error) {
                error.getStackTrace();
            }
        }

        public function get result(): SearchResultAnalyzer {
            return this._result;
        }

        /**
         * 検索結果のページ数を返します。代替の検索APIでは、取得できる上限までに制限します。
         */
        public function get pageCount(): int {
            var count: int = Math.ceil(this._result.totalCount / 100);
            return this._isFallback ? Math.min(count, ApiNvSearchAccess.MAX_PAGE) : count;
        }

        public function createSearchList(): ArrayCollection {
            var arrayCollection: ArrayCollection = new ArrayCollection();

            var index: int = (this._page - 1) * 100;

            for each(var searchItem: SearchResultItem in this._result.itemList) {

                index++;

                var videoId: String = searchItem.videoId;
                var videoCondition: String = "";
                var video: NNDDVideo = LibraryManagerBuilder.instance.libraryManager.isExist(searchItem.videoId);
                // AS3 の var は繰り返しの中でも1つなので、毎回空に戻す
                var localURL: String = null;
                if (video != null) {
                    localURL = video.getDecodeUrl();
                    if (video.isEconomy) {
                        videoCondition = "動画(低画質)保存済\n右クリックから再生できます。";
                    } else {
                        videoCondition = "動画保存済\n右クリックから再生できます。";
                    }
                }

                var videoStatus: String = "再生:" + NumberUtil.addComma(String(searchItem.playCount)) + " コメント:" +
                                          NumberUtil.addComma(String(searchItem.commentCount)) + "\nマイリスト:" +
                                          NumberUtil.addComma(String(searchItem.myListCount)) + "\n" +
                                          searchItem.lastResBody;

                arrayCollection.addItem({
                                            dataGridColumn_ranking: index,
                                            dataGridColumn_preview: searchItem.thumbImgUrl,
                                            dataGridColumn_videoName: searchItem.title + "\n    再生時間 " +
                                                                      searchItem.videoLength + "\n    投稿日時 " +
                                                                      searchItem.contribute,
                                            dataGridColumn_videoInfo: videoStatus,
                                            dataGridColumn_condition: videoCondition,
                                            dataGridColumn_videoPath: localURL,
                                            dataGridColumn_nicoVideoUrl: "http://www.nicovideo.jp/watch/" +
                                                                         searchItem.videoId
                                        });

            }

            return arrayCollection;

        }

    }
}