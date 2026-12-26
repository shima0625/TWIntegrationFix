// Settings page: the server for new accounts, and the server of each account.
#import <UIKit/UIKit.h>
#import <objc/message.h>
#include <dlfcn.h>
#import "../src/TIServers.h"

// Only what this page uses. Do not redeclare the _specifiers ivar.
@interface PSSpecifier:NSObject
+ (instancetype)preferenceSpecifierNamed:(NSString *)name target:(id)target set:(SEL)set get:(SEL)get detail:(Class)detail cell:(long)cell edit:(Class)edit;
- (void)setProperty:(id)value forKey:(NSString *)key;
- (id)propertyForKey:(NSString *)key;
- (void)setKeyboardType:(int)type autoCaps:(int)caps autoCorrection:(int)correction;
@end
@interface PSListController:UIViewController
- (void)reloadSpecifiers;
@end
enum{TIGroup=0,TITitleValue=4,TIEditText=8};

@interface TIPrefsController:PSListController
@end
@implementation TIPrefsController
- (NSString *)text:(NSString *)key {return [[NSBundle bundleForClass:self.class]localizedStringForKey:key value:key table:nil];}
- (PSSpecifier *)group:(NSString *)title footer:(NSString *)footer {
 PSSpecifier *group=[PSSpecifier preferenceSpecifierNamed:title target:self set:NULL get:NULL detail:nil cell:TIGroup edit:nil];
 if(footer)[group setProperty:footer forKey:@"footerText"];return group;
}
- (PSSpecifier *)field:(NSString *)title token:(NSString *)key user:(NSString *)user {
 PSSpecifier *field=[PSSpecifier preferenceSpecifierNamed:title target:self set:@selector(setServer:specifier:) get:@selector(server:) detail:nil cell:TIEditText edit:nil];
 [field setProperty:@"bridge.example.com" forKey:@"placeholder"];
 if(key)[field setProperty:key forKey:@"TIKey"];
 if(user)[field setProperty:user forKey:@"TIUser"];
 [field setKeyboardType:UIKeyboardTypeURL autoCaps:UITextAutocapitalizationTypeNone autoCorrection:UITextAutocorrectionTypeNo];
 return field;
}
- (PSSpecifier *)value:(SEL)getter {
 return [PSSpecifier preferenceSpecifierNamed:[self text:@"SERVER"] target:self set:NULL get:getter detail:nil cell:TITitleValue edit:nil];
}
- (NSArray *)accounts {
 dlopen("/System/Library/Frameworks/Accounts.framework/Accounts",RTLD_LAZY);
 Class cls=NSClassFromString(@"ACAccountStore");if(!cls)return nil;
 // An account reads its credential through its store, which it does not keep.
 static id store;store=[cls new];
 id type=((id(*)(id,SEL,id))objc_msgSend)(store,NSSelectorFromString(@"accountTypeWithAccountTypeIdentifier:"),@"com.apple.twitter");
 return type?((id(*)(id,SEL,id))objc_msgSend)(store,NSSelectorFromString(@"accountsWithAccountType:"),type):nil;
}
- (NSArray *)specifiers {
 NSArray *current=[self valueForKey:@"_specifiers"];if(current)return current;
 NSMutableArray *list=[NSMutableArray arrayWithObjects:[self group:[self text:@"NEW"] footer:[self text:@"NEW_FOOTER"]],[self field:[self text:@"SERVER"] token:nil user:nil],nil];
 NSMutableArray *rows=[NSMutableArray array];NSMutableDictionary *servers=[NSMutableDictionary dictionary];
 NSDictionary *known=TIPreferences()[@"Servers"];NSString *fallback=TIDefaultServer();BOOL complete=YES;
 NSArray *accounts=[self accounts];
 for(id account in accounts){
  NSString *name=[account valueForKey:@"username"]?:@"?",*token=[[account valueForKey:@"credential"]valueForKey:@"oauthToken"];
  name=[@"@" stringByAppendingString:name];
  if([token hasSuffix:@"-TEWEBSESSION"]){
   [rows addObject:@[name,[self value:@selector(twitterName:)],@""]];continue;
  }
  NSString *key=TITokenKey(token);if(!key){
   complete=NO;[rows addObject:@[name,[self field:[self text:@"SERVER"] token:nil user:name],[self text:@"SIGN_IN"]]];continue;
  }
  // Written down now, so that a later change of the first field only affects
  // accounts added after it.
  NSString *server=known[key]?:fallback;if(server.length)servers[key]=server;
  [rows addObject:@[name,[self field:[self text:@"SERVER"] token:key user:name],TIPendingServer(name)?[self text:@"SIGN_IN"]:@""]];
 }
 // Also drops entries of accounts that no longer exist.
 if(accounts.count&&complete&&![servers isEqual:known?:@{}]){
  NSMutableDictionary *values=[TIPreferences()mutableCopy];values[@"Servers"]=servers;
  if(!values[@"DefaultServer"]&&fallback.length)values[@"DefaultServer"]=fallback;
  TISavePreferences(values);
 }
 // One group per account: names and addresses are too long to share a row.
 for(NSArray *row in rows)[list addObjectsFromArray:@[[self group:row[0] footer:[row[2]length]?row[2]:row==rows.lastObject?[self text:@"ACCOUNTS_FOOTER"]:nil],row[1]]];
 if(!rows.count)[list addObject:[self group:[self text:@"ACCOUNTS"] footer:[self text:@"NO_ACCOUNTS"]]];
 [self setValue:list forKey:@"_specifiers"];return list;
}
- (id)twitterName:(PSSpecifier *)specifier {return @"Twitter";}
- (id)server:(PSSpecifier *)specifier {
 NSString *key=[specifier propertyForKey:@"TIKey"];
 NSString *next=TIPendingServer([specifier propertyForKey:@"TIUser"]);if(next)return next;
 return key?TIPreferences()[@"Servers"][key]?:@"":TIDefaultServer();
}
- (void)setServer:(NSString *)value specifier:(PSSpecifier *)specifier {
 NSString *key=[specifier propertyForKey:@"TIKey"],*user=[specifier propertyForKey:@"TIUser"];
 value=[value?:@"" stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
 if([value isEqual:[self server:specifier]])return;
 if((value.length||user)&&!TIServerURL(value)){
  [[[UIAlertView alloc]initWithTitle:[self text:@"INVALID"] message:value delegate:nil cancelButtonTitle:@"OK" otherButtonTitles:nil]show];
  [self performSelector:@selector(reloadSpecifiers) withObject:nil afterDelay:0];return;
 }
 if(user){
  BOOL same=key&&[value isEqual:TIPreferences()[@"Servers"][key]];TISetPendingServer(user,same?nil:value);
  if(!same)[[[UIAlertView alloc]initWithTitle:user message:[self text:@"SIGN_IN"] delegate:nil cancelButtonTitle:@"OK" otherButtonTitles:nil]show];
  [self performSelector:@selector(reloadSpecifiers) withObject:nil afterDelay:0];return;
 }
 NSMutableDictionary *values=[TIPreferences()mutableCopy];values[@"DefaultServer"]=value;TISavePreferences(values);
}
- (void)viewWillDisappear:(BOOL)animated {[self.view endEditing:YES];[super viewWillDisappear:animated];}
@end
