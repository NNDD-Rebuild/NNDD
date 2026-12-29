package org.mineap.nndd.player {
    import flash.events.NetStatusEvent;
    import flash.net.NetStream;

    import mx.core.mx_internal;

    import org.osmf.media.videoClasses.VideoSurface;
    import org.osmf.net.NetStreamLoadTrait;
    import org.osmf.traits.MediaTraitType;

    import spark.components.VideoDisplay;

    use namespace mx_internal;

    public class PatchedVideoDisplay extends VideoDisplay {

        private var _hookedStream: NetStream = null;

        public function get videoSurfaceObject(): VideoSurface {
            return this.videoPlayer.displayObject as VideoSurface;
        }

        /**
         * 動画を最後まで読み込んでいないとき、OSMF は読み込み済みの範囲へのシークも受け付けない(動画の大きさが
         * 分からない場合)。そのときは NetStream を直接シークする。
         */
        override public function seek(time: Number): void {
            var stream: NetStream = this.videoPlayer.canSeekTo(time) ? null : this.netStream;
            if (stream == null) {
                super.seek(time);
                return;
            }
            if (_hookedStream != stream) {
                _hookedStream = stream;
                stream.addEventListener(NetStatusEvent.NET_STATUS, netStatusHandler);
            }
            stream.seek(time);
        }

        /** 実際に再生した位置(秒)。途中で切れたときも、currentTime は動画の長さになるため */
        public function get streamTime(): Number {
            var stream: NetStream = this.netStream;
            return (stream == null) ? 0 : stream.time;
        }

        private function get netStream(): NetStream {
            if (this.videoPlayer.media == null) {
                return null;
            }
            var trait: NetStreamLoadTrait = this.videoPlayer.media.getTrait(MediaTraitType.LOAD) as NetStreamLoadTrait;
            return (trait == null) ? null : trait.netStream;
        }

        /** 読み込んでいない位置へシークすると再生が止まるので、シークできる最後の位置へ移動し直す */
        private function netStatusHandler(event: NetStatusEvent): void {
            if (event.info.code == "NetStream.Seek.InvalidTime" && Number(event.info.details) >= 0) {
                NetStream(event.currentTarget).seek(Number(event.info.details));
            }
        }
    }
}
