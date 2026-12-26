#pragma once
// v1 <-> GraphQL without a 1.1 step in between: v1 parameters become GraphQL
// variables, and GraphQL results become v1 objects. Only what the iOS 6
// integration calls and reads is covered.
static id TIAt(id node,NSString *path){
 for(NSString *key in [path componentsSeparatedByString:@"."]){if(![node isKindOfClass:NSDictionary.class])return nil;node=node[key];}
 return node==NSNull.null?nil:node;
}
// GraphQL is moving user fields out of "legacy"; the first place that has one wins.
static id TIPick(id node,NSArray *paths,Class cls,id fallback){
 for(NSString *path in paths){id value=TIAt(node,path);if([value isKindOfClass:cls])return value;}
 return fallback;
}
static NSString *TIString(id node,NSArray *paths){return TIPick(node,paths,NSString.class,@"");}
static NSNumber *TINumber(id node,NSArray *paths){return TIPick(node,paths,NSNumber.class,@0);}

static NSDictionary *TIUser(id result){
 NSString *ident=TIAt(result,@"rest_id"),*screen=TIString(result,@[@"core.screen_name",@"legacy.screen_name"]);
 if(!TEStandaloneIdentifier(ident)||!screen.length)return nil;
 NSString *avatar=TIString(result,@[@"avatar.image_url",@"legacy.profile_image_url_https"]);
 return @{@"id":@([ident longLongValue]),@"id_str":ident,@"screen_name":screen,
  @"name":TIPick(result,@[@"core.name",@"legacy.name"],NSString.class,screen),
  @"created_at":TIString(result,@[@"core.created_at",@"legacy.created_at"]),
  @"description":TIString(result,@[@"profile_bio.description",@"legacy.description"]),
  @"location":TIString(result,@[@"location.location",@"legacy.location"]),
  @"url":TIString(result,@[@"website.url",@"legacy.url"]),
  @"profile_image_url":avatar,@"profile_image_url_https":avatar,
  @"protected":@([TINumber(result,@[@"privacy.protected",@"legacy.protected"])boolValue]),
  @"verified":@([TINumber(result,@[@"verification.verified",@"legacy.verified"])boolValue]),
  @"following":@([TINumber(result,@[@"relationship_perspectives.following",@"legacy.following"])boolValue]),
  @"followers_count":TINumber(result,@[@"relationship_counts.followers",@"legacy.followers_count"]),
  @"friends_count":TINumber(result,@[@"relationship_counts.following",@"legacy.friends_count"]),
  @"statuses_count":TINumber(result,@[@"tweet_counts.tweets",@"legacy.statuses_count"]),
  @"favourites_count":TINumber(result,@[@"action_counts.favorites_count",@"legacy.favourites_count"]),
  @"listed_count":TINumber(result,@[@"legacy.listed_count"]),@"geo_enabled":@NO};
}
// A created tweet. Only its id is required: once Twitter has the tweet, a missing
// field must not turn into an error that makes the user post it again.
static NSDictionary *TITweet(id result,NSString *sent,NSString *account){
 if([TIAt(result,@"tweet")isKindOfClass:NSDictionary.class])result=result[@"tweet"];
 NSString *ident=TIAt(result,@"rest_id");if(!TEStandaloneIdentifier(ident))return nil;
 NSString *text=TIPick(result,@[@"note_tweet.note_tweet_results.result.text",@"legacy.full_text"],NSString.class,sent?:@"");
 NSString *parent=TIString(result,@[@"legacy.in_reply_to_status_id_str"]);
 return @{@"id":@([ident longLongValue]),@"id_str":ident,@"text":text,
  @"created_at":TIString(result,@[@"legacy.created_at"]),
  @"source":TIPick(result,@[@"source",@"legacy.source"],NSString.class,@"web"),
  @"user":TIUser(TIAt(result,@"core.user_results.result"))?:@{@"id":@([account longLongValue]),@"id_str":account},
  @"in_reply_to_status_id":parent.length?@([parent longLongValue]):NSNull.null,@"in_reply_to_status_id_str":parent.length?parent:NSNull.null,
  @"truncated":@NO,@"favorited":@NO,@"retweeted":@NO,@"retweet_count":@0,@"geo":NSNull.null,@"coordinates":NSNull.null,@"place":NSNull.null};
}
// The follow list as twitterd can take it.
// - It keeps next_cursor in 32 bits, Twitter's cursors need 64: it gets small numbers.
// - It saves a page one user at a time and answers no @ search until the page is
//   done. The tweet sheet has already dropped its results by then but not
//   reloaded its table, and crashes if that table is laid out. So a page from Twitter
//   is handed over in small pieces, which lets searches in between.
enum{TIFriendsPiece=20};
static NSMutableDictionary *TIPending; // number -> {users: not handed over yet, cursor: Twitter's next page}
static NSDictionary *TITakePending(NSString *number){
 @synchronized(NSURLProtocol.class){
  NSNumber *key=@(number.integerValue);NSDictionary *entry=TIPending[key];
  [TIPending removeObjectForKey:key];return entry;
 }
}
static NSDictionary *TIFriendsReply(NSArray *users,NSString *cursor){
 NSUInteger count=MIN(users.count,(NSUInteger)TIFriendsPiece);
 NSArray *rest=[users subarrayWithRange:NSMakeRange(count,users.count-count)];NSNumber *next=@0;
 if(rest.count||(cursor.length&&![cursor isEqual:@"0"])){
  @synchronized(NSURLProtocol.class){
   static NSInteger last;
   if(!TIPending)TIPending=[NSMutableDictionary dictionary];
   if(TIPending.count>8)[TIPending removeAllObjects]; // lists that were given up
   next=@(++last);TIPending[next]=@{@"users":rest,@"cursor":cursor?:@"0"};
  }
 }
 return @{@"users":[users subarrayWithRange:NSMakeRange(0,count)],@"next_cursor":next,@"next_cursor_str":next.stringValue,@"previous_cursor":@0,@"previous_cursor_str":@"0"};
}
// Only what twitterd stores.
static NSArray *TIFriendRecords(NSArray *users){
 NSMutableArray *records=[NSMutableArray arrayWithCapacity:users.count];
 for(id user in users){
  NSString *ident=TIAt(user,@"id_str"),*screen=TIAt(user,@"screen_name");
  if(![ident isKindOfClass:NSString.class]||![screen isKindOfClass:NSString.class])continue;
  NSString *avatar=TIString(user,@[@"profile_image_url",@"profile_image_url_https"]);
  [records addObject:@{@"id":@(ident.longLongValue),@"id_str":ident,@"screen_name":screen,@"name":TIPick(user,@[@"name"],NSString.class,screen),@"profile_image_url":avatar}];
 }
 return records;
}
