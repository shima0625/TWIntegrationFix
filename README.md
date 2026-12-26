# TwintegrationFix

> [!CAUTION]
> **このTweakは、生成AIとの対話によるバイブコーディングで開発しています。コードと文書にAI生成部分があります。**

iOS 6に組み込まれているTwitter機能を、もう一度使えるようにするTweakです。「設定」のTwitterアカウントと、写真アプリなどの共有シートからの投稿に対応します。

接続先はアカウントごとに選べます。Twitterのアカウントと、[TwitterBridge](https://github.com/Preloading/TwitterAPIBridge)のサーバーを使うBlueskyのアカウントを、1台に一緒に登録できます。Twitterとの通信は端末の中で変換するので、中継サーバーは使いません。

非公式のTweakです。Twitter、Bluesky、Appleとは関係ありません。

## 動作環境

- 脱獄済みiOS 6（32bit）
- TLS 1.2に対応させるTweak（次のどちらか1つ。同時には入れられません）
  - TLSFix 1.1以降（`com.skyglow.tlsfix`）
  - STBridge

|端末|TLS 1.2対応|確認したこと|
|---|---|---|
|iPhone 4S（iOS 6.1.3）|TLSFix 1.3|TwitterとBlueskyのログイン、画像付きの投稿|
|iPhone 5（iOS 6.1.4）|STBridge 1.0.0|TwitterとBlueskyのログイン、Blueskyへの画像付きの投稿|

TLSFixは、入れるだけでシステム全体に働きます。一部のアプリが動かなくなることがあります。

STBridgeは、使う対象を設定で選びます。`accountsd`、`twitterd`、`sociald`と設定アプリの4つをオンにしてください。初めの3つは「system daemons」の中にあります。

### BlueTweetyとの関係

BlueTweetyとは同じ部分を書き換えるため、一緒には入れられません。Blueskyだけを使うなら、BlueTweetyでも足ります。

## 使い方

### Twitterのアカウント

1. 「設定」→「Twitter」を開きます。
2. ユーザ名に任意の文字列、パスワードにTwitterの`auth_token`（Cookieの値）を入れてサインインします。

`auth_token`があれば、パスワードなしでアカウントを操作できます。他人に渡さないでください。

### Blueskyのアカウント

1. 「設定」→「TwintegrationFix」を開き、「新しく追加するアカウント」の接続先にTwitterBridgeのサーバーのアドレスを入れます。
2. 「設定」→「Twitter」で、Blueskyのハンドルとアプリパスワードを入れてサインインします。

ログイン情報は、選んだサーバーに送られます。信頼できるサーバーを使ってください。

### 接続先を変える

「設定」→「TwintegrationFix」で、そのアカウントの接続先を書き換えます。そのあと「設定」→「Twitter」でパスワードを入れ直すと、新しい接続先に切り替わります。入れ直すまでは、今の接続先を使います。

## できないこと

- 返信やフォローなど、iOS 6の共有シートと設定にない操作
- Twitterアプリの修正。Twitter 5.0.3には[TweetEnabler+](https://github.com/shima0625/TweetEnabler-plus)を使ってください。アプリと「設定」のアカウントは別々に登録します

## 送信される情報

- `auth_token`は端末のアカウント情報に保存し、Twitterにだけ送ります。TwitterBridgeのサーバーには送りません。
- 接続先の設定には、アカウントを見分けるためのハッシュ値を保存します。接続先を変えたときは、パスワードを入れ直すまでユーザ名も保存します。パスワードや`auth_token`は書き込みません。

## ログ

ふだんはログを残しません。不具合を調べるときは、`/var/mobile/Library/Logs/TwintegrationFix`フォルダを作り、権限を`mobile`ユーザーが書き込めるようにして、端末を再起動してください。フォルダを消すと記録も止まります。ログにはパスワードや`auth_token`を書き込みません。

## ビルド

[Theos](https://theos.dev/)とiPhoneOS 9.3 SDKを使います。`make package`を実行すると、`packages/`にdebができます。

`src/legacy5/`などの通信処理は、TweetEnabler+からコピーしたものです。更新するときは`python tools/sync_te.py <TweetEnabler+のフォルダ>`を実行します。

## 謝辞

- BlueTweety（[@ObscureMosquito](https://github.com/ObscureMosquito)、[@bag-xml](https://github.com/bag-xml)）: iOS 6のTwitter機能の接続先を変えて、再び使えるようにした先行のTweakです。動作を調べて参考にしました。コードは使っていません
- [TwitterAPIBridge](https://github.com/Preloading/TwitterAPIBridge)（[@Preloading](https://github.com/Preloading)）: Blueskyのアカウントが使うサーバーです。APIの応答の形も参考にしました
- [TweetEnabler](https://github.com/himais0giiiin/TweetEnabler)（[@himais0giiiin](https://github.com/himais0giiiin)）: Twitterとの通信処理の元になったTweakです
- [XClientTransaction](https://github.com/iSarabjitDhiman/XClientTransaction)（[@iSarabjitDhiman](https://github.com/iSarabjitDhiman)）、[twscrape](https://github.com/vladkens/twscrape)（[@vladkens](https://github.com/vladkens)）: Twitterとの通信の実装で参考にしました
- [@potechilike](https://github.com/potechilike): 「TwintegrationFix」という名前の案をいただきました

## ライセンス

[GPLv3](LICENSE)です。元にしたソフトウェアの著作権表示と許諾文は[出典とライセンス](THIRD_PARTY_NOTICES.md)に記載しています。
