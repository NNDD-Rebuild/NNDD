package org.mineap.nndd.player {
    import flash.crypto.generateRandomBytes;
    import flash.events.Event;
    import flash.events.IOErrorEvent;
    import flash.events.OutputProgressEvent;
    import flash.events.ProgressEvent;
    import flash.events.SecurityErrorEvent;
    import flash.events.ServerSocketConnectEvent;
    import flash.net.ServerSocket;
    import flash.net.Socket;
    import flash.net.URLLoader;
    import flash.net.URLRequest;
    import flash.utils.ByteArray;

    /**
     * 取得している途中の動画を、届いた分から再生できるように、同じPC内(127.0.0.1)へ HTTP で流す。
     *
     * 動画は1回だけ、先頭から流す。接続される前に受け取ったデータはメモリに置いておく。
     * 他のプログラムやウェブサイトから取得されないように、URL には毎回違うランダムな文字列を入れる。
     */
    public class LocalVideoServer {

        private static const MAX_REQUEST_LENGTH: int = 16384;

        private var _server: ServerSocket;
        private var _token: String = "";
        private var _sockets: Array = [];
        private var _videoSocket: Socket = null;
        private var _pending: ByteArray = new ByteArray();
        private var _isEnded: Boolean = false;
        private var _isComplete: Boolean = false;
        private var _isSent: Boolean = false;
        private var _isReady: Boolean = false;
        private var _checkLoader: URLLoader = new URLLoader();

        /** 待ち受けを始める。始められないときは例外を投げる */
        public function LocalVideoServer() {
            var bytes: ByteArray = generateRandomBytes(16);
            while (bytes.bytesAvailable > 0) {
                _token += bytes.readUnsignedInt().toString(16);
            }

            _server = new ServerSocket();
            _server.addEventListener(ServerSocketConnectEvent.CONNECT, connectHandler);
            _server.bind(0, "127.0.0.1");
            _server.listen();

            // プロキシの設定などで自分自身へ接続できない環境があるため、使う前に確かめる
            _checkLoader.addEventListener(Event.COMPLETE, function (event: Event): void {
                _isReady = (_checkLoader.data == _token);
            });
            _checkLoader.addEventListener(IOErrorEvent.IO_ERROR, ignore);
            _checkLoader.addEventListener(SecurityErrorEvent.SECURITY_ERROR, ignore);
            _checkLoader.load(new URLRequest(baseUrl + "/check"));
        }

        /** 接続できることを確かめ終わったかどうか */
        public function get isReady(): Boolean {
            return _isReady;
        }

        public function get videoUrl(): String {
            return baseUrl + "/video.flv";
        }

        private function get baseUrl(): String {
            return "http://127.0.0.1:" + _server.localPort + "/" + _token;
        }

        /** 動画の続きを流す */
        public function write(data: ByteArray): void {
            if (_videoSocket == null) {
                _pending.writeBytes(data);
            } else if (_videoSocket.connected) {
                _videoSocket.writeBytes(data);
                _videoSocket.flush();
            }
        }

        /** 動画の終わりまで送り終わったかどうか。false のまま再生が終わったら、途中で切れている */
        public function get isSent(): Boolean {
            return _isSent;
        }

        /**
         * これ以上は渡さないことを知らせる。送り終わると接続を閉じる
         * @param isComplete 動画の終わりまで渡したかどうか
         */
        public function end(isComplete: Boolean = true): void {
            if (_isEnded) {
                return;
            }
            _isEnded = true;
            _isComplete = isComplete;
            closeIfSent();
        }

        /** 途中でも送信をやめて、待ち受けを終わる */
        public function close(): void {
            try {
                _checkLoader.close();
            } catch (error: Error) {
                // 確認は終わっている
            }
            for each (var socket: Socket in _sockets) {
                closeSocket(socket);
            }
            _sockets = [];
            _pending.clear();
            if (_server.bound) {
                _server.close();
            }
        }

        private function connectHandler(event: ServerSocketConnectEvent): void {
            var socket: Socket = event.socket;
            var request: String = "";
            _sockets.push(socket);
            socket.addEventListener(IOErrorEvent.IO_ERROR, ignore);
            socket.addEventListener(ProgressEvent.SOCKET_DATA, function (event: ProgressEvent): void {
                request += socket.readUTFBytes(socket.bytesAvailable);
                if (request.indexOf("\r\n\r\n") >= 0) {
                    // 確認に使った接続が、続けて動画の取得にも使われることがある
                    var path: String = request.split(" ")[1];
                    request = "";
                    answer(socket, path);
                } else if (request.length > MAX_REQUEST_LENGTH) {
                    closeSocket(socket);
                }
            });
        }

        private function answer(socket: Socket, path: String): void {
            if (path == "/" + _token + "/video.flv" && _videoSocket == null) {
                // 長さは最後まで取得しないと決まらないので、接続を閉じることで終わりを知らせる
                socket.writeUTFBytes("HTTP/1.1 200 OK\r\nContent-Type: video/x-flv\r\nConnection: close\r\n\r\n");
                socket.addEventListener(OutputProgressEvent.OUTPUT_PROGRESS, function (event: Event): void {
                    closeIfSent();
                });
                _videoSocket = socket;
                write(_pending);
                _pending.clear();
                closeIfSent();
            } else if (path == "/" + _token + "/check") {
                socket.writeUTFBytes(
                    "HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nContent-Length: " + _token.length + "\r\n\r\n" + _token
                );
                socket.flush();
            } else {
                closeSocket(socket);
            }
        }

        private function closeIfSent(): void {
            if (_isEnded && _videoSocket != null && _videoSocket.connected && _videoSocket.bytesPending == 0) {
                _isSent = _isComplete;
                closeSocket(_videoSocket);
            }
        }

        private static function closeSocket(socket: Socket): void {
            try {
                socket.close();
            } catch (error: Error) {
                // 相手が先に閉じている
            }
        }

        private static function ignore(event: Event): void {
        }
    }
}
