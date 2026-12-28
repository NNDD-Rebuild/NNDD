package org.mineap.nndd.util {
    import flash.events.ErrorEvent;
    import flash.events.Event;
    import flash.events.IOErrorEvent;
    import flash.events.SecurityErrorEvent;
    import flash.utils.getTimer;

    import org.mineap.nicovideo4as.loader.ThumbInfoLoader;
    import org.mineap.nndd.LogManager;

    /**
     * 動画IDから、サムネイル画像の実際のURLを getthumbinfo API で調べます。
     *
     * 現行のサムネイル画像URLには動画IDから推測できない数字が付くことがあり、動画IDだけでは組み立てられません。
     */
    public class ThumbUrlResolver {

        /** 同時に実行する問い合わせの数 */
        private static const MAX_CONNECTIONS: int = 3;

        /** 通信に失敗した動画を、もう一度問い合わせるまでの時間(ミリ秒) */
        private static const RETRY_INTERVAL: int = 60 * 1000;

        /** PathMaker.getThumbImgUrl() が返すURL */
        private static const API_URL_PATTERN: RegExp = /^https?:\/\/ext\.nicovideo\.jp\/api\/getthumbinfo\/(\w+)$/;

        /** 廃止されたサーバーのURL。以前のバージョンが保存したライブラリや履歴に残っている */
        private static const OLD_URL_PATTERN: RegExp = /^https?:\/\/[\w\-]+\.smilevideo\.jp\/smile\?i=(\d+)/;

        private static const _instance: ThumbUrlResolver = new ThumbUrlResolver();

        /** 動画ID → 画像のURL。画像が無いことが分かった動画は空文字 */
        private var _cache: Object = {};

        /** 動画ID → 通信に失敗した時刻 */
        private var _failedTimes: Object = {};

        /** 動画ID → 結果を待っている関数の配列 */
        private var _callbacks: Object = {};

        private var _queue: Array = [];

        private var _connections: int = 0;

        public static function get instance(): ThumbUrlResolver {
            return _instance;
        }

        /**
         * 実際のURLを調べる必要があるURLなら、その動画IDを返します。そのまま表示できるURLやパスなら null を返します。
         */
        public static function getUnresolvedId(source: Object): String {
            var url: String = source as String;
            if (url == null) {
                return null;
            }
            var result: Array = API_URL_PATTERN.exec(url);
            if (result == null) {
                // 旧URLには sm / nm / so の区別が無いので、数字だけを返す
                result = OLD_URL_PATTERN.exec(url);
            }
            return result != null ? result[1] : null;
        }

        /**
         * サムネイル画像のURLを調べ、callback(url: String) を呼び出します。見つからなければ url は空文字です。
         * 結果が分かっている場合は、この関数の中で callback を呼び出します。
         */
        public function resolve(id: String, callback: Function): void {
            if (_cache.hasOwnProperty(id)) {
                callback(_cache[id]);
                return;
            }
            if (_failedTimes.hasOwnProperty(id)) {
                if (getTimer() - _failedTimes[id] < RETRY_INTERVAL) {
                    callback("");
                    return;
                }
                delete _failedTimes[id];
            }
            if (_callbacks.hasOwnProperty(id)) {
                _callbacks[id].push(callback);
                return;
            }
            _callbacks[id] = [callback];
            _queue.push(id);
            next();
        }

        private function next(): void {
            while (_connections < MAX_CONNECTIONS && _queue.length > 0) {
                // スクロール中は、後から要求された(今見えている)動画を先に調べる
                var id: String = _queue.pop();
                _connections++;
                load(id, /^\d+$/.test(id) ? ["sm" + id, "nm" + id, "so" + id] : [id]);
            }
        }

        private function load(id: String, candidates: Array): void {
            var loader: ThumbInfoLoader = new ThumbInfoLoader();

            loader.addEventListener(Event.COMPLETE, function (event: Event): void {
                var url: String = "";
                try {
                    var xml: XML = new XML(loader.data);
                    if (xml.@status == "ok") {
                        url = xml.thumb.thumbnail_url.toString();
                    }
                } catch (error: Error) {
                    fail(id, error.toString());
                    return;
                }
                if (url == "" && candidates.length > 1) {
                    load(id, candidates.slice(1));
                    return;
                }
                _cache[id] = url;
                finish(id, url);
            });

            var errorHandler: Function = function (event: ErrorEvent): void {
                fail(id, event.text);
            };
            loader.addEventListener(IOErrorEvent.IO_ERROR, errorHandler);
            loader.addEventListener(SecurityErrorEvent.SECURITY_ERROR, errorHandler);

            loader.getThumbInfo(candidates[0]);
        }

        private function fail(id: String, message: String): void {
            LogManager.instance.addLog("サムネイル画像のURLの取得に失敗:" + id + ":" + message);
            _failedTimes[id] = getTimer();
            finish(id, "");
        }

        private function finish(id: String, url: String): void {
            var callbacks: Array = _callbacks[id];
            delete _callbacks[id];
            _connections--;
            next();
            for each(var callback: Function in callbacks) {
                callback(url);
            }
        }

    }
}
