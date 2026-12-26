#pragma once
// Uploads in small pieces. The TLS 1.2 bridge used on iOS 6 (STBridge) can fail
// with NSURLErrorSecureConnectionFailed when a large body is written at once
// (measured: 150 KB and up; the same body in 16 KB pieces, 20 ms apart, passes).
// Plain C and Core Foundation: used from ARC and non-ARC files alike.
#import <Foundation/Foundation.h>
#include <unistd.h>
enum {TIPacedPiece=16384,TIPacedMinimum=65536};
static void TIPaceBody(NSMutableURLRequest *request,NSData *body){
 // iOS 7 and later have TLS 1.2 themselves.
 if(body.length<TIPacedMinimum||kCFCoreFoundationVersionNumber>=847.2){[request setHTTPBody:body];return;}
 CFReadStreamRef input=NULL;CFWriteStreamRef output=NULL;
 CFStreamCreateBoundPair(NULL,&input,&output,TIPacedPiece);
 if(!input||!output){if(input)CFRelease(input);if(output)CFRelease(output);[request setHTTPBody:body];return;}
 [request setValue:[NSString stringWithFormat:@"%lu",(unsigned long)body.length] forHTTPHeaderField:@"Content-Length"];
 [request setHTTPBodyStream:(__bridge NSInputStream *)input];CFRelease(input);
 dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT,0),^{
  NSUInteger length=body.length,at=0; // the block keeps the body
  if(CFWriteStreamOpen(output))while(at<length){
   CFIndex sent=CFWriteStreamWrite(output,(const UInt8 *)body.bytes+at,(CFIndex)MIN((NSUInteger)TIPacedPiece,length-at));
   if(sent<=0)break; // the request is gone
   at+=(NSUInteger)sent;usleep(20000);
  }
  CFWriteStreamClose(output);CFRelease(output);
 });
}
