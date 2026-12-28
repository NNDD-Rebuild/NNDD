package org.mineap.nndd.view {
    import mx.controls.Image;

    import org.mineap.nndd.util.ThumbUrlResolver;

    /**
     * サムネイル画像を表示します。
     *
     * PathMaker.getThumbImgUrl() のURLや、廃止されたサーバーのURLが source に設定されたときは、
     * 実際の画像のURLを調べてから表示します。
     */
    public class ThumbImage extends Image {

        /** URLを調べている動画のID。調べていなければ null */
        private var _resolvingId: String = null;

        public function ThumbImage() {
            super();
        }

        [Bindable("sourceChanged")]
        override public function get source(): Object {
            return super.source;
        }

        override public function set source(value: Object): void {
            var id: String = ThumbUrlResolver.getUnresolvedId(value);

            if (id == null) {
                _resolvingId = null;
                super.source = value;
                return;
            }
            if (id == _resolvingId) {
                return;
            }

            _resolvingId = id;
            var isDone: Boolean = false;
            ThumbUrlResolver.instance.resolve(id, function (url: String): void {
                isDone = true;
                // 待っている間に、一覧のスクロールなどで別の画像が設定されていれば何もしない
                if (_resolvingId == id) {
                    _resolvingId = null;
                    setImageSource(url);
                }
            });
            if (!isDone) {
                // 使い回された部品に、前の動画の画像を残さない
                setImageSource(null);
            }
        }

        // クロージャの中では super を使えないため、関数に分ける
        private function setImageSource(value: Object): void {
            super.source = value;
        }

    }
}
