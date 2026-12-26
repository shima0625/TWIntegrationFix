#pragma once
// Which server an account uses. Twitter accounts are recognised by their token and
// have no entry. Every other account belongs to the server it signed in to;
// the preferences file keeps that by a hash of the token, never the token.
// Shared by the tweak and its settings page.
#import <Foundation/Foundation.h>
#import <CommonCrypto/CommonDigest.h>
static NSString *const TIPreferencesPath=@"/var/mobile/Library/Preferences/com.shima.twintegrationfix.plist";
static NSDictionary *TIPreferences(void){return [NSDictionary dictionaryWithContentsOfFile:TIPreferencesPath]?:@{};}
static BOOL TISavePreferences(NSDictionary *values){return [values writeToFile:TIPreferencesPath atomically:YES];}

// "host", "host:port", "http://host:port/prefix". No scheme means https.
static NSURL *TIServerURL(NSString *text){
 if(![text isKindOfClass:NSString.class])return nil;
 text=[text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
 while([text hasSuffix:@"/"])text=[text substringToIndex:text.length-1];
 if(!text.length)return nil;
 if([text rangeOfString:@"://"].location==NSNotFound)text=[@"https://" stringByAppendingString:text];
 NSURL *url=[NSURL URLWithString:text];NSString *scheme=url.scheme.lowercaseString;
 if(!([scheme isEqual:@"https"]||[scheme isEqual:@"http"])||!url.host.length||url.user||url.query||url.fragment)return nil;
 return url;
}
// For accounts without an entry. Until it is set here, BlueTweety's own
// setting is used, so that its accounts keep working.
static NSString *TIDefaultServer(void){
 id value=TIPreferences()[@"DefaultServer"];
 if(!value)value=[NSDictionary dictionaryWithContentsOfFile:@"/var/mobile/Library/Preferences/bag.skyglow.bluetweetypreferences.plist"][@"URLEndpoint"];
 return [value isKindOfClass:NSString.class]?value:@"";
}
static NSString *TITokenKey(NSString *token){
 NSData *data=[token dataUsingEncoding:NSUTF8StringEncoding];if(!data.length)return nil;
 unsigned char hash[CC_SHA1_DIGEST_LENGTH];CC_SHA1(data.bytes,(CC_LONG)data.length,hash);
 NSMutableString *key=[NSMutableString string];for(int i=0;i<CC_SHA1_DIGEST_LENGTH;i++)[key appendFormat:@"%02x",hash[i]];
 return key;
}
static NSString *TIServerForToken(NSString *token){
 NSString *key=TITokenKey(token);id value=key?TIPreferences()[@"Servers"][key]:nil;
 return [value isKindOfClass:NSString.class]&&[value length]?value:TIDefaultServer();
}
// A token only works at the server that issued it, so a new server for an
// existing account waits here, by user name, until the next sign-in.
static NSString *TIUserKey(NSString *name){
 if(![name isKindOfClass:NSString.class])return nil;
 name=[name stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"@ "]].lowercaseString;return name.length?name:nil;
}
static NSString *TIPendingServer(NSString *name){
 NSString *key=TIUserKey(name);id value=key?TIPreferences()[@"NextServers"][key]:nil;
 return [value isKindOfClass:NSString.class]&&[value length]?value:nil;
}
static BOOL TISetPendingServer(NSString *name,NSString *server){
 NSString *key=TIUserKey(name);if(!key)return NO;
 NSMutableDictionary *values=[NSMutableDictionary dictionaryWithDictionary:TIPreferences()],*next=[NSMutableDictionary dictionaryWithDictionary:values[@"NextServers"]?:@{}];
 if(server.length)next[key]=server;else [next removeObjectForKey:key];
 values[@"NextServers"]=next;return TISavePreferences(values);
}
static BOOL TIRememberServer(NSString *token,NSString *server){
 NSString *key=TITokenKey(token);if(!key||!server.length)return NO;
 NSMutableDictionary *values=[TIPreferences()mutableCopy],*servers=[values[@"Servers"]mutableCopy]?:[NSMutableDictionary dictionary];
 if([servers[key]isEqual:server])return YES;
 servers[key]=server;values[@"Servers"]=servers;return TISavePreferences(values);
}
