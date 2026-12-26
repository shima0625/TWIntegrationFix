#pragma once
// TweetEnabler+ keeps its web sessions in its own keychain item. Here the
// session belongs to the iOS account: the Twitter auth_token is the account's OAuth
// token secret. Only ct0 is cached, in memory, per process.
static NSMutableDictionary *TICSRF;
static NSDictionary *TISessionLoad(NSString *account){
 if(!TEStandaloneIdentifier(account))return nil;
 // iOS 10's login plugin asks for the full name from inside accountsd, before the
 // account is saved. Only the session of that login can answer; asking the account
 // store there would make accountsd wait for itself.
 if(kCFCoreFoundationVersionNumber>=847.2&&[NSProcessInfo.processInfo.processName isEqual:@"accountsd"]){
  @synchronized(NSURLProtocol.class){Log([NSString stringWithFormat:@"session of this login=%d",TICSRF[account]!=nil]);return [TICSRF[account]mutableCopy];}
 }
 Class cls=NSClassFromString(@"ACAccountStore");if(!cls){Log(@"session: no account store");return nil;}
 id store=[cls new],type=((id(*)(id,SEL,id))objc_msgSend)(store,NSSelectorFromString(@"accountTypeWithAccountTypeIdentifier:"),@"com.apple.twitter");
 NSArray *accounts=type?((id(*)(id,SEL,id))objc_msgSend)(store,NSSelectorFromString(@"accountsWithAccountType:"),type):nil;
 NSString *wanted=[account stringByAppendingString:@"-TEWEBSESSION"],*secret=nil;
 for(id item in accounts){
  id credential=[item valueForKey:@"credential"];
  if([[credential valueForKey:@"oauthToken"]isEqual:wanted]&&TEWebAuthTokenShape([credential valueForKey:@"oauthTokenSecret"]))secret=[credential valueForKey:@"oauthTokenSecret"];
 }
 Log([NSString stringWithFormat:@"session accounts=%lu found=%d",(unsigned long)accounts.count,secret!=nil]);
 // iOS 5 also asks for the account's details before it saves the account. The process
 // that has just signed in still knows the session.
 if(!secret&&kCFCoreFoundationVersionNumber<793.0){@synchronized(NSURLProtocol.class){return [TICSRF[account]mutableCopy];}}
 if(!secret)return nil;
 NSMutableDictionary *session=[NSMutableDictionary dictionaryWithObject:secret forKey:@"auth_token"];
 @synchronized(NSURLProtocol.class){NSDictionary *cached=TICSRF[account];if([cached[@"auth_token"]isEqual:secret]&&cached[@"ct0"])session[@"ct0"]=cached[@"ct0"];}
 return session;
}
static OSStatus TISessionSave(NSString *account,NSDictionary *session){
 if(!account||!session)return errSecParam;
 @synchronized(NSURLProtocol.class){if(!TICSRF)TICSRF=[NSMutableDictionary dictionary];TICSRF[account]=session;}
 return errSecSuccess;
}
#define TEWebSessionLoad TISessionLoad
#define TEWebSessionSave TISessionSave
