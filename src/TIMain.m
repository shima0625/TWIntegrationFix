// Twitter accounts for the Twitter integration of iOS 5 to 10 (Settings account, share sheet).
// GPL-3.0. Sending, signing, web sessions and image upload are the Twitter
// 5.0.x code of TweetEnabler+ (legacy5/TE5Core.h). Unlike there, v1 is never
// turned into 1.1 on the way: see TIDirect.h.
//
// accountsd signs in with xAuth: the password field carries the web
// auth_token. The answer stores that token as the account's OAuth token
// *secret*, which iOS keeps per account and only ever uses for signing, so it
// is never part of a request. Later requests carry "<user id>-TEWEBSESSION"
// as the OAuth token; those are Twitter accounts and are answered here. Requests of
// every other account go to that account's own server (TIServers.h) unchanged.
#import <Foundation/Foundation.h>
#import <Security/Security.h>
#import <CommonCrypto/CommonDigest.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <CoreText/CoreText.h>
#include <fcntl.h>
#include <unistd.h>
#include <sys/stat.h>
#include <pthread.h>
#include <stdlib.h>
// 64-bit has one objc_msgSend for every return type; the shared code names the 32-bit one.
#ifdef __arm64__
#define objc_msgSend_stret objc_msgSend
#endif
#import "legacy5/TE5Core.h"
#import "TIDirect.h"
#import "TIServers.h"
#import "TIPaced.h"

static NSString *const TIForwarded=@"TIForwarded";
typedef enum {TINone,TILogin,TIRefuse,TIRequest,TIForward} TIKind;
static BOOL TIIsToken(NSString *token){return [token hasSuffix:@"-TEWEBSESSION"];}
// The server of a request that does not belong to a Twitter account. The signature
// covers the old address; TwitterBridge does not check it.
static NSURL *TIForwardServer(NSURLRequest *request){
 NSString *token=TE5FormValue(request.HTTPBody,@"x_auth_access_token")?:TEStandaloneOAuthToken([request valueForHTTPHeaderField:@"Authorization"]);
 if(TIIsToken(token))return nil;
 if(!token.length&&[request.URL.path hasSuffix:@"/oauth/access_token"])
  return TIServerURL(TIPendingServer(TE5FormValue(request.HTTPBody,@"x_auth_username"))?:TIDefaultServer());
 return TIServerURL(token.length?TIServerForToken(token):TIDefaultServer());
}
static TIKind TIClassify(NSURLRequest *request){
 NSString *host=request.URL.host.lowercaseString;
 BOOL api=[host isEqual:@"api.twitter.com"]||[host isEqual:@"upload.twitter.com"];
 // BlueTweety, if installed, has already put its server in place of Twitter's.
 if(!(api||[host isEqual:@"twitter.com"]||[host hasSuffix:@".twitter.com"]||TE5IsBridgeHost(host)))return TINone;
 if([request.URL.path hasSuffix:@"/oauth/access_token"]){
  // A login whose password cannot be inspected must not leave the device:
  // it could carry a Twitter auth_token to the bridge.
  if(!request.HTTPBody.length)return TIRefuse;
  if(TEWebSessionInput(TE5FormValue(request.HTTPBody,@"x_auth_password")))return TILogin;
  return TIForwardServer(request)?TIForward:TIRefuse;
 }
 if(TEStandaloneAccount(request))return TIRequest;
 // Without a token only calls to the API itself are ours, not web pages.
 if(!api&&!TEStandaloneOAuthToken([request valueForHTTPHeaderField:@"Authorization"]))return TINone;
 NSURL *server=TIForwardServer(request);
 return server&&![server.host.lowercaseString isEqual:host]?TIForward:TINone;
}

@interface TIProtocol:TE5Protocol
@end
@implementation TIProtocol
+ (BOOL)canInitWithRequest:(NSURLRequest *)request {
 if([[request valueForHTTPHeaderField:@"X-TweetEnabler-Internal"]isEqual:@"1"]||[NSURLProtocol propertyForKey:TIForwarded inRequest:request])return NO;
 return TIClassify(request)!=TINone;
}
- (void)ti_begin {
 self.startedAt=CFAbsoluteTimeGetCurrent();self.clientThread=NSThread.currentThread;
 NSString *mode=NSRunLoop.currentRunLoop.currentMode;
 self.clientModes=mode&&![mode isEqual:NSDefaultRunLoopMode]?@[NSDefaultRunLoopMode,mode]:@[NSDefaultRunLoopMode];
 self.queue=[NSOperationQueue new];self.queue.maxConcurrentOperationCount=1;
}
- (void)startLoading {
 NSString *path=self.request.URL.path;
 if(TIClassify(self.request)==TIRefuse){
  [self ti_begin];Log(@"login refused");
  [self te5_deliverData:[@"This login could not be checked." dataUsingEncoding:NSUTF8StringEncoding] status:401 contentType:@"text/plain"];return;
 }
 if(TIClassify(self.request)==TIForward){[self ti_begin];[self ti_forward];return;}
 // Sent while an account is being deleted. iOS has no push destination there.
 if([path rangeOfString:@"/account/push_destinations"].location!=NSNotFound){[self ti_begin];[self te5_deliverJSON:@{} status:200];return;}
 [self ti_begin];self.body=[self te5_readBody];
 NSDictionary *params=[self te5_parameters];
 Log([NSString stringWithFormat:@"request %@ %@ bytes=%lu",self.request.HTTPMethod,path,(unsigned long)self.body.length]);
 if(TIClassify(self.request)==TILogin){[self te5_login:params];return;}
 if([path hasSuffix:@"/account/settings.json"]){[self ti_settings];return;}
 NSString *name=TE5StripJSON(path);
 for(NSString *prefix in @[@"/1/",@"/1.1/"])if([name hasPrefix:prefix])name=[name substringFromIndex:prefix.length];
 if([name isEqual:@"help/configuration"]||[name isEqual:@"apps/configuration"]){[self te5_deliverJSON:T5Configuration() status:200];return;}
 // Twitter has no place search for this; a tweet goes out without a place.
 if([name isEqual:@"geo/nearby_places"]||[name isEqual:@"geo/search"]){[self te5_deliverJSON:@{@"result":@{@"places":@[]}} status:200];return;}
 self.account=TEStandaloneAccount(self.request);self.session=TEWebSessionLoad(self.account);
 if(!self.session){[self ti_error:401 code:32 message:nil];return;}
 self.route=[TE5Route new];self.route.path=name;self.route.query=[params mutableCopy];
 if([self.session[@"ct0"]length])[self ti_route];else [self ti_bootstrap];
}

- (void)ti_forward {
 NSURL *server=TIForwardServer(self.request);
 NSString *address=self.request.URL.absoluteString;NSRange scheme=[address rangeOfString:@"://"];
 NSUInteger from=scheme.location==NSNotFound?0:NSMaxRange(scheme);
 NSRange slash=[address rangeOfString:@"/" options:0 range:NSMakeRange(from,address.length-from)];
 NSURL *url=slash.location==NSNotFound?nil:[NSURL URLWithString:[server.absoluteString stringByAppendingString:[address substringFromIndex:slash.location]]];
 if(!url){[self ti_error:400 code:44 message:@"Invalid server"];return;}
 BOOL login=[url.path hasSuffix:@"/oauth/access_token"];NSData *body=[self te5_readBody];
 NSMutableURLRequest *request=[self.request mutableCopy];request.URL=url;
 [request setValue:nil forHTTPHeaderField:@"Host"];if(body)TIPaceBody(request,body);
 [NSURLProtocol setProperty:@YES forKey:TIForwarded inRequest:request];
 [NSURLConnection sendAsynchronousRequest:request queue:self.queue completionHandler:^(NSURLResponse *response,NSData *data,NSError *error){
  NSHTTPURLResponse *http=[response isKindOfClass:NSHTTPURLResponse.class]?(NSHTTPURLResponse *)response:nil;
  if(error||!http){
   Log([NSString stringWithFormat:@"forward %@ to %@ error=%@/%ld",self.request.URL.path,server.host,error.domain,(long)error.code]);
   [self te5_failError:error?:[NSError errorWithDomain:NSURLErrorDomain code:NSURLErrorBadServerResponse userInfo:nil]];return;
  }
  if(login&&http.statusCode==200){
   NSString *token=TE5FormValue(data,@"oauth_token"),*text=server.absoluteString;
   if([text hasPrefix:@"https://"])text=[text substringFromIndex:8];
   // A server must not be able to hand out a token that means "Twitter" here.
   if(TIIsToken(token)){[self te5_deliverData:nil status:401 contentType:@"text/plain"];return;}
   Log([NSString stringWithFormat:@"login at %@ saved=%d",server.host,TIRememberServer(token,text)]);
   TISetPendingServer(TE5FormValue(self.request.HTTPBody,@"x_auth_username"),nil);
  }
  Log([NSString stringWithFormat:@"forward %@ %@ to %@ status=%ld",self.request.HTTPMethod,self.request.URL.path,server.host,(long)http.statusCode]);
  if(!login&&http.statusCode>=400&&http.statusCode!=404&&data.length<400)Log([@"answer " stringByAppendingString:[[NSString alloc]initWithData:data encoding:NSUTF8StringEncoding]?:@"-"]);
  [self te5_deliverData:data status:http.statusCode contentType:http.allHeaderFields[@"Content-Type"]];
 }];
}

// v1 clients read "error"; twitterd knows these two sentences.
- (void)ti_error:(NSInteger)status code:(NSInteger)code message:(NSString *)message {
 if(code==187)message=@"Status is a duplicate.";
 if(status==401||code==32)message=@"Could not authenticate with OAuth.";
 [self te5_deliverJSON:@{@"error":message.length?message:@"Internal error",@"errors":@[@{@"code":@(code),@"message":message?:@""}]} status:status];
}
// Runs a GraphQL request; `done` gets the JSON of a successful answer.
- (void)ti_graphql:(NSURLRequest *)request name:(NSString *)name done:(void (^)(id json))done {
 if(!request){[self ti_error:400 code:44 message:@"Invalid request parameters"];return;}
 [self te5_send:request completion:^(NSData *data,NSHTTPURLResponse *response,NSError *error){
  if(error){[self te5_failError:error];return;}
  id json=data.length?[NSJSONSerialization JSONObjectWithData:data options:0 error:NULL]:nil;
  NSArray *errors=TIAt(json,@"errors");NSDictionary *first=[errors isKindOfClass:NSArray.class]&&errors.count&&[errors[0]isKindOfClass:NSDictionary.class]?errors[0]:nil;
  NSInteger status=response.statusCode,code=[first[@"code"]respondsToSelector:@selector(integerValue)]?[first[@"code"]integerValue]:0;
  Log([NSString stringWithFormat:@"graphql %@ status=%ld bytes=%lu code=%ld",name,(long)status,(unsigned long)data.length,(long)code]);
  if(status<200||status>=300){[self ti_error:status>=400?status:502 code:code?:131 message:first[@"message"]];return;}
  // Partial answers carry errors next to data; a refused one has no data.
  if(first&&![[TIAt(json,@"data")allValues]count]){[self ti_error:code==32?401:403 code:code?:131 message:first[@"message"]];return;}
  done(json);
 }];
}
- (NSURLRequest *)ti_userRequest:(NSString *)screenName ident:(NSString *)ident {
 BOOL byID=TEStandaloneIdentifier(ident);if(!byID&&!screenName.length)return nil;
 return TEStandaloneGraphQLRequest(nil,byID?@"UserByRestId":@"UserByScreenName",byID?@{@"userId":ident,@"withGrokTranslatedBio":@NO}:@{@"screen_name":screenName,@"withGrokTranslatedBio":@NO},TE5Preferences(),self.session,NO);
}
static id TIUserResult(id json){return TIAt(json,@"data.user.result")?:TIAt(json,@"data.user_results.result")?:TIAt(json,@"data.user_result_by_screen_name.result");}

- (void)ti_route {
 NSString *name=self.route.path;NSDictionary *q=self.route.query;
 if([name isEqual:@"statuses/update"]){
  if([[self.request valueForHTTPHeaderField:@"Content-Type"]hasPrefix:@"multipart/"]){
   NSDictionary *parts=TE5Multipart(self.body,[self.request valueForHTTPHeaderField:@"Content-Type"]);
   for(NSString *key in parts){NSString *text=[[NSString alloc]initWithData:parts[key][@"data"] encoding:NSUTF8StringEncoding];if(text)self.route.query[key]=text;}
  }
  [self ti_post];return;
 }
 if([name isEqual:@"statuses/update_with_media"]){[self te5_mediaPost];return;} // comes back in te5_startRoute
 if([name isEqual:@"account/verify_credentials"]){
  [self ti_graphql:TEStandaloneGraphQLRequest(nil,@"Viewer",@{@"withCommunitiesMemberships":@NO},TE5Preferences(),self.session,NO) name:@"Viewer" done:^(id json){
   NSDictionary *user=TIUser(TIAt(json,@"data.viewer.user_results.result"));
   if(user)[self te5_deliverJSON:user status:200];else [self ti_error:401 code:32 message:nil];
  }];return;
 }
 if([name isEqual:@"users/show"]){
  [self ti_graphql:[self ti_userRequest:q[@"screen_name"] ident:q[@"user_id"]] name:@"User" done:^(id json){
   NSDictionary *user=TIUser(TIUserResult(json));
   if(user)[self te5_deliverJSON:user status:200];else [self ti_error:404 code:50 message:@"Not found"];
  }];return;
 }
 if([name isEqual:@"users/lookup"]){
  NSString *ids=q[@"user_id"],*names=q[@"screen_name"];
  NSURLRequest *request=ids.length?TEStandaloneGraphQLRequest(nil,@"UsersByRestIds",@{@"userIds":[ids componentsSeparatedByString:@","]},TE5Preferences(),self.session,NO)
   :names.length?TEStandaloneGraphQLRequest(nil,@"UsersByScreenNames",@{@"screen_names":[names componentsSeparatedByString:@","]},TE5Preferences(),self.session,NO):nil;
  [self ti_graphql:request name:@"Users" done:^(id json){
   NSMutableArray *users=[NSMutableArray array];id rows=TIAt(json,@"data.users");
   if([rows isKindOfClass:NSArray.class])for(id row in rows){NSDictionary *user=TIUser(TIAt(row,@"result"));if(user)[users addObject:user];}
   if(users.count)[self te5_deliverJSON:users status:200];else [self ti_error:404 code:17 message:@"No user matches for specified terms"];
  }];return;
 }
 if([name isEqual:@"friendships/show"]){
  // GraphQL answers from the signed-in account's side, which is the source here.
  [self ti_graphql:[self ti_userRequest:q[@"target_screen_name"] ident:q[@"target_id"]] name:@"Friendship" done:^(id json){
   id result=TIUserResult(json);NSDictionary *user=TIUser(result);
   if(!user){[self ti_error:404 code:50 message:@"Not found"];return;}
   NSNumber *following=user[@"following"],*followed=@([TINumber(result,@[@"relationship_perspectives.followed_by",@"legacy.followed_by"])boolValue]);
   [self te5_deliverJSON:@{@"relationship":@{
    @"source":@{@"id":@([self.account longLongValue]),@"id_str":self.account,@"following":following,@"followed_by":followed},
    @"target":@{@"id":user[@"id"],@"id_str":user[@"id_str"],@"screen_name":user[@"screen_name"],@"following":followed,@"followed_by":following}}} status:200];
  }];return;
 }
 if([name isEqual:@"statuses/friends"]){[self ti_friends];return;}
 if([name hasPrefix:@"users/profile_image"]||[name isEqual:@"account/profile_image"]){
  NSString *screen=q[@"screen_name"]?:([name hasPrefix:@"users/profile_image/"]?name.lastPathComponent:nil),*size=q[@"size"];
  [self ti_graphql:[self ti_userRequest:screen ident:screen?nil:q[@"user_id"]?:self.account] name:@"Avatar" done:^(id json){
   NSString *url=TIUser(TIUserResult(json))[@"profile_image_url_https"];
   if(!url.length){[self ti_error:404 code:50 message:@"Not found"];return;}
   NSString *suffix=[size isEqual:@"original"]?@"":[@[@"bigger",@"mini"]containsObject:size?:@""]?[@"_" stringByAppendingString:size]:@"_normal";
   url=[url stringByReplacingOccurrencesOfString:@"_normal" withString:suffix];
   [self te5_send:[NSURLRequest requestWithURL:[NSURL URLWithString:url]] completion:^(NSData *data,NSHTTPURLResponse *response,NSError *error){
    if(error){[self te5_failError:error];return;}
    [self te5_deliverData:data status:response.statusCode contentType:response.MIMEType?:@"image/jpeg"];
   }];
  }];return;
 }
 Log([NSString stringWithFormat:@"unsupported %@ %@",self.request.HTTPMethod,name]);
 [self ti_error:404 code:34 message:@"Not found"];
}
// The follow list TweetEnabler+ uses. It is a REST endpoint of Twitter itself, and
// its users already have the v1 layout.
- (void)ti_friends {
 NSDictionary *q=self.route.query;NSMutableDictionary *query=[@{@"count":@"200",@"skip_status":@"1",@"include_user_entities":@"false"}mutableCopy];
 if([q[@"screen_name"]length])query[@"screen_name"]=q[@"screen_name"];else query[@"user_id"]=TEStandaloneIdentifier(q[@"user_id"])?q[@"user_id"]:self.account;
 NSString *asked=q[@"cursor"];
 if(asked.length&&asked.integerValue>0){
  NSDictionary *pending=TITakePending(asked);
  // Without an entry the number is from an earlier run: end the list.
  if(!pending||[pending[@"users"]count]){
   NSDictionary *reply=TIFriendsReply(pending[@"users"]?:@[],pending[@"cursor"]);
   Log([NSString stringWithFormat:@"friends asked=%@ next=%@%@",asked,reply[@"next_cursor"],pending?@"":@" unknown"]);
   [self te5_deliverJSON:reply status:200];return;
  }
  query[@"cursor"]=pending[@"cursor"];
 }
 NSMutableURLRequest *request=[NSMutableURLRequest requestWithURL:[NSURL URLWithString:[@"https://x.com/i/api/1.1/friends/list.json?" stringByAppendingString:TE5Query(query)]]];
 if(!TEStandaloneApplyWebSession(request,self.session)){[self ti_error:401 code:32 message:nil];return;}
 dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT,0),^{
  T5HeaderCurrent(25); // te5_send signs this path only when the material is ready
  [self te5_send:request completion:^(NSData *data,NSHTTPURLResponse *response,NSError *error){
   if(error){[self te5_failError:error];return;}
   id json=data.length?[NSJSONSerialization JSONObjectWithData:data options:0 error:NULL]:nil;id users=TIAt(json,@"users");
   Log([NSString stringWithFormat:@"friends status=%ld users=%lu",(long)response.statusCode,(unsigned long)([users isKindOfClass:NSArray.class]?[users count]:0)]);
   // Not a 401: a refused list does not mean the login expired.
   if(response.statusCode!=200||![users isKindOfClass:NSArray.class]){[self ti_error:response.statusCode==429?429:502 code:131 message:nil];return;}
   NSDictionary *reply=TIFriendsReply(TIFriendRecords(T5Fixup(users,0)),[json[@"next_cursor_str"]description]);
   Log([NSString stringWithFormat:@"friends asked=%@ next=%@",asked?:@"-",reply[@"next_cursor"]]);
   [self te5_deliverJSON:reply status:200];
  }];
 });
}
// Variables as TweetEnabler+ sends them (TEStandaloneBuildPlan, TELegacyPost).
- (void)ti_post {
 NSDictionary *q=self.route.query;NSString *text=[q[@"status"]isKindOfClass:NSString.class]?q[@"status"]:@"",*parent=q[@"in_reply_to_status_id"],*media=q[@"media_ids"];
 if(![self.request.HTTPMethod isEqual:@"POST"]||(!text.length&&!media.length)){[self ti_error:403 code:170 message:@"Missing required parameter: status"];return;}
 NSMutableDictionary *variables=[@{@"tweet_text":text,@"dark_request":@NO,@"semantic_annotation_ids":@[],
  @"media":@{@"media_entities":media.length?@[@{@"media_id":media,@"tagged_users":@[]}]:@[],@"possibly_sensitive":@(TEStandaloneTrue(q[@"possibly_sensitive"]))}}mutableCopy];
 if(TEStandaloneIdentifier(parent))variables[@"reply"]=@{@"in_reply_to_tweet_id":parent,@"exclude_reply_user_ids":@[]};
 NSString *operation=text.length>280?@"CreateNoteTweet":@"CreateTweet";
 [self ti_graphql:TEStandaloneGraphQLRequest(nil,operation,variables,TE5Preferences(),self.session,YES) name:operation done:^(id json){
  NSDictionary *tweet=TITweet(TIAt(json,@"data.create_tweet.tweet_results.result")?:TIAt(json,@"data.notetweet_create.tweet_results.result"),text,self.account);
  if(tweet){[self te5_deliverJSON:tweet status:200];return;}
  NSArray *errors=TIAt(json,@"errors");NSDictionary *first=[errors isKindOfClass:NSArray.class]&&errors.count&&[errors[0]isKindOfClass:NSDictionary.class]?errors[0]:nil;
  NSInteger code=[first[@"code"]respondsToSelector:@selector(integerValue)]?[first[@"code"]integerValue]:131;
  Log([NSString stringWithFormat:@"post refused code=%ld",(long)code]);
  [self ti_error:403 code:code message:first[@"message"]];
 }];
}

// TweetEnabler+ answers fixed values here; the Settings page shows these to
// the user, so read the real ones. Changes are refused, not faked.
- (void)ti_settings {
 if(![self.request.HTTPMethod isEqual:@"GET"]){Log(@"settings change refused");[self te5_fail:403 code:131 message:@"Change this setting on the Twitter website."];return;}
 self.account=TEStandaloneAccount(self.request);self.session=TEWebSessionLoad(self.account);
 NSMutableURLRequest *request=[NSMutableURLRequest requestWithURL:[NSURL URLWithString:@"https://x.com/i/api/1.1/account/settings.json"] cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:30];
 if(!self.session||!TEStandaloneApplyWebSession(request,self.session)){[self te5_fail:400 code:215 message:@"Bad Authentication data"];return;}
 dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT,0),^{
  T5HeaderCurrent(25); // te5_send signs this path only when the material is ready
  [self te5_send:request completion:^(NSData *data,NSHTTPURLResponse *response,NSError *error){
   if(error){[self te5_failError:error];return;}
   NSDictionary *json=data.length?[NSJSONSerialization JSONObjectWithData:data options:0 error:NULL]:nil;
   if(response.statusCode!=200||![json isKindOfClass:NSDictionary.class]){[self te5_fail:response.statusCode==200?502:response.statusCode code:131 message:@"Internal error"];return;}
   NSMutableDictionary *result=[NSMutableDictionary dictionary];
   for(NSString *key in @[@"screen_name",@"protected",@"geo_enabled",@"discoverable_by_email",@"language",@"time_zone",@"sleep_time"]){id value=json[key];if(value&&value!=NSNull.null)result[key]=value;}
   [self te5_deliverJSON:result status:200];
  }];
 });
}

// The account stores no ct0. Fetch one the way the TweetEnabler+ login does;
// te5_send keeps it from the response.
- (void)ti_bootstrap {
 NSMutableURLRequest *bootstrap=[NSMutableURLRequest requestWithURL:[NSURL URLWithString:@"https://x.com/i/api/1.1/account/settings.json"] cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:30];
 [bootstrap setValue:TEStandaloneWebBearer forHTTPHeaderField:@"Authorization"];
 [bootstrap setValue:[@"auth_token=" stringByAppendingString:self.session[@"auth_token"]] forHTTPHeaderField:@"Cookie"];
 [bootstrap setValue:@"https://x.com" forHTTPHeaderField:@"Origin"];[bootstrap setValue:@"https://x.com/" forHTTPHeaderField:@"Referer"];
 [bootstrap setValue:@"gzip, deflate" forHTTPHeaderField:@"Accept-Encoding"];
 [self te5_send:bootstrap completion:^(NSData *data,NSHTTPURLResponse *response,NSError *error){
  if(error){[self te5_failError:error];return;}
  Log([NSString stringWithFormat:@"csrf ready=%d",[self.session[@"ct0"]length]>0]);
  [self ti_route];
 }];
}
// TweetEnabler+ continues here after an image upload, with media_ids set.
- (void)te5_startRoute {[self ti_post];}

// As in TweetEnabler+, but the account keeps the auth_token (see the top).
- (void)te5_verifyLogin {
 NSMutableURLRequest *viewer=TEStandaloneGraphQLRequest(nil,@"Viewer",@{@"withCommunitiesMemberships":@NO},TE5Preferences(),self.session,NO);
 if(!viewer){[self te5_deliverData:[@"Invalid auth_token." dataUsingEncoding:NSUTF8StringEncoding] status:401 contentType:@"text/plain"];return;}
 [self te5_send:viewer completion:^(NSData *data,NSHTTPURLResponse *response,NSError *error){
  if(error){[self te5_failError:error];return;}
  id json=data.length?[NSJSONSerialization JSONObjectWithData:data options:0 error:NULL]:nil;
  NSDictionary *identity=response.statusCode==200?TEStandaloneLoginIdentity(json):nil;
  if(!identity){[self te5_deliverData:[@"Twitter rejected the auth_token." dataUsingEncoding:NSUTF8StringEncoding] status:401 contentType:@"text/plain"];return;}
  Log(@"login ok");TISessionSave(identity[@"user_id"],self.session);
  NSString *body=[NSString stringWithFormat:@"oauth_token=%@&oauth_token_secret=%@&user_id=%@&screen_name=%@&x_auth_expires=0",identity[@"oauth_token"],self.session[@"auth_token"],identity[@"user_id"],TE5Encode(identity[@"screen_name"])];
  [self te5_deliverData:[body dataUsingEncoding:NSUTF8StringEncoding] status:200 contentType:@"text/plain; charset=utf-8"];
 }];
}
@end

__attribute__((constructor)) static void TIInstall(void){@autoreleasepool{
 // The filter names Social.framework, so this is loaded into every app that uses
 // it. The Twitter app has its own accounts: see TweetEnabler+.
 if([NSBundle.mainBundle.bundleIdentifier hasPrefix:@"com.atebits.Tweetie2"])return;
 // Logs are kept only while this folder exists; nothing creates it.
 NSString *dir=@"/var/mobile/Library/Logs/TWIntegrationFix";
 if([NSFileManager.defaultManager fileExistsAtPath:dir])LogPath=[dir stringByAppendingFormat:@"/%@.log",NSProcessInfo.processInfo.processName];
 TE5InstallFoundationShims();
 [NSURLProtocol registerClass:TIProtocol.class];
 Log([NSString stringWithFormat:@"loaded %s bundle=%@",TE_BUILD_VERSION,NSBundle.mainBundle.bundleIdentifier?:@"-"]);
}}
