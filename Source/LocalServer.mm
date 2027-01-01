#import "LocalServer.h"
#import <Network/Network.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

static const NSUInteger kMaxRequestBytes = 64 * 1024;

@implementation LocalServer {
    nw_listener_t _listener;
    dispatch_queue_t _queue;
    NSString* _rootPath; // 심볼릭 링크를 모두 푼 경로
    NSString* _host;     // "127.0.0.1:포트"
}

- (instancetype)initWithRoot:(NSURL*)root {
    self = [super init];
    _root = root;
    _rootPath = root.URLByResolvingSymlinksInPath.path;
    _queue = dispatch_queue_create("local-server", DISPATCH_QUEUE_SERIAL);
    return self;
}

- (void)dealloc {
    if (_listener) nw_listener_cancel(_listener);
}

- (void)startWithCompletion:(void (^)(NSURL*))completion {
    nw_parameters_t parameters =
        nw_parameters_create_secure_tcp(NW_PARAMETERS_DISABLE_PROTOCOL, NW_PARAMETERS_DEFAULT_CONFIGURATION);
    nw_parameters_set_local_endpoint(parameters, nw_endpoint_create_host("127.0.0.1", "0"));
    _listener = nw_listener_create(parameters);
    if (!_listener) return completion(nil);

    nw_listener_set_queue(_listener, _queue);
    __weak LocalServer* weakSelf = self;
    nw_listener_set_new_connection_handler(_listener, ^(nw_connection_t connection) {
        LocalServer* server = weakSelf;
        if (!server) return nw_connection_cancel(connection);
        nw_connection_set_queue(connection, server->_queue);
        nw_connection_start(connection);
        [server receive:connection buffer:[NSMutableData data]];
    });
    __block BOOL reported = NO;
    nw_listener_set_state_changed_handler(_listener, ^(nw_listener_state_t state, nw_error_t) {
        if (reported || (state != nw_listener_state_ready && state != nw_listener_state_failed)) return;
        reported = YES;
        NSURL* url = nil;
        LocalServer* server = weakSelf;
        if (server && state == nw_listener_state_ready) {
            server->_host = [NSString stringWithFormat:@"127.0.0.1:%u", nw_listener_get_port(server->_listener)];
            url = [NSURL URLWithString:[NSString stringWithFormat:@"http://%@/", server->_host]];
        }
        dispatch_async(dispatch_get_main_queue(), ^{ completion(url); });
    });
    nw_listener_start(_listener);
}

- (void)stop {
    if (_listener) nw_listener_cancel(_listener);
    _listener = nil;
}

#pragma mark - 요청

- (void)receive:(nw_connection_t)connection buffer:(NSMutableData*)buffer {
    nw_connection_receive(connection, 1, 16 * 1024,
                          ^(dispatch_data_t content, nw_content_context_t, bool complete, nw_error_t error) {
        if (content) [buffer appendData:(NSData*)content];
        NSRange end = [buffer rangeOfData:[NSData dataWithBytes:"\r\n\r\n" length:4]
                                  options:0
                                    range:NSMakeRange(0, buffer.length)];
        if (end.location != NSNotFound) {
            NSString* head = [[NSString alloc] initWithData:[buffer subdataWithRange:NSMakeRange(0, end.location)]
                                                   encoding:NSISOLatin1StringEncoding];
            [self respond:connection head:head];
        } else if (error || complete || buffer.length > kMaxRequestBytes) {
            nw_connection_cancel(connection);
        } else {
            [self receive:connection buffer:buffer];
        }
    });
}

- (void)respond:(nw_connection_t)connection head:(NSString*)head {
    NSArray<NSString*>* lines = [head componentsSeparatedByString:@"\r\n"];
    NSArray<NSString*>* request = [lines[0] componentsSeparatedByString:@" "];
    NSMutableDictionary<NSString*, NSString*>* headers = [NSMutableDictionary dictionary];
    for (NSString* line in [lines subarrayWithRange:NSMakeRange(1, lines.count - 1)]) {
        NSRange colon = [line rangeOfString:@":"];
        if (colon.location == NSNotFound) continue;
        headers[[line substringToIndex:colon.location].lowercaseString] =
            [[line substringFromIndex:colon.location + 1] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    }
    BOOL headOnly = [request[0] isEqual:@"HEAD"];
    if (request.count != 3 || (!headOnly && ![request[0] isEqual:@"GET"])) {
        return [self send:connection status:@"405 Method Not Allowed" headers:@{} body:nil headOnly:NO];
    }
    // 다른 웹사이트가 도메인 이름을 이 주소로 돌려 게임 파일을 읽는 것을 막는다.
    if (![headers[@"host"] isEqual:_host]) {
        return [self send:connection status:@"403 Forbidden" headers:@{} body:nil headOnly:headOnly];
    }

    NSString* rawPath = [request[1] componentsSeparatedByString:@"?"][0];
    NSString* path = [self filePathFor:rawPath.stringByRemovingPercentEncoding];
    BOOL isDirectory = NO;
    if (path) [NSFileManager.defaultManager fileExistsAtPath:path isDirectory:&isDirectory];
    if (isDirectory) {
        if (![rawPath hasSuffix:@"/"]) {
            NSString* location = [NSString stringWithFormat:@"http://%@%@/", _host, rawPath];
            return [self send:connection status:@"301 Moved Permanently" headers:@{@"Location" : location} body:nil headOnly:headOnly];
        }
        path = [path stringByAppendingPathComponent:@"index.html"];
    }
    NSData* data = path ? [NSData dataWithContentsOfFile:path options:NSDataReadingMappedIfSafe error:nil] : nil;
    if (!data) return [self send:connection status:@"404 Not Found" headers:@{} body:nil headOnly:headOnly];

    NSMutableDictionary* reply = [@{@"Content-Type" : [self mimeTypeFor:path], @"Accept-Ranges" : @"bytes"} mutableCopy];
    NSString* range = headers[@"range"];
    if (!range) return [self send:connection status:@"200 OK" headers:reply body:data headOnly:headOnly];

    // 소리와 영상은 WebKit이 구간을 나누어 요청한다.
    NSRange part = [self parseRange:range length:data.length];
    if (part.location == NSNotFound) {
        reply[@"Content-Range"] = [NSString stringWithFormat:@"bytes */%lu", data.length];
        return [self send:connection status:@"416 Range Not Satisfiable" headers:reply body:nil headOnly:headOnly];
    }
    reply[@"Content-Range"] =
        [NSString stringWithFormat:@"bytes %lu-%lu/%lu", part.location, NSMaxRange(part) - 1, data.length];
    [self send:connection status:@"206 Partial Content" headers:reply body:[data subdataWithRange:part] headOnly:headOnly];
}

// 게임 폴더 밖이나 숨김 파일(.git, .env 등)을 가리키면 nil을 반환한다.
- (NSString*)filePathFor:(NSString*)urlPath {
    if (![urlPath hasPrefix:@"/"] || [urlPath containsString:[NSString stringWithFormat:@"%C", (unichar)0]]) return nil;
    for (NSString* component in [urlPath componentsSeparatedByString:@"/"]) {
        if ([component hasPrefix:@"."]) return nil;
    }
    NSString* path = [_rootPath stringByAppendingPathComponent:urlPath].stringByResolvingSymlinksInPath;
    BOOL inside = [path isEqual:_rootPath] || [path hasPrefix:[_rootPath stringByAppendingString:@"/"]];
    return inside ? path : nil;
}

- (NSRange)parseRange:(NSString*)header length:(NSUInteger)length {
    const NSRange invalid = NSMakeRange(NSNotFound, 0);
    NSScanner* scanner = [NSScanner scannerWithString:header];
    if (length == 0 || ![scanner scanString:@"bytes=" intoString:nil]) return invalid;
    unsigned long long first = 0, last = length - 1;
    if ([scanner scanString:@"-" intoString:nil]) {
        unsigned long long suffix = 0;
        if (![scanner scanUnsignedLongLong:&suffix] || suffix == 0) return invalid;
        first = suffix >= length ? 0 : length - suffix;
    } else {
        if (![scanner scanUnsignedLongLong:&first] || ![scanner scanString:@"-" intoString:nil]) return invalid;
        unsigned long long value = 0;
        if ([scanner scanUnsignedLongLong:&value]) last = MIN(value, length - 1);
    }
    return first > last ? invalid : NSMakeRange(first, last - first + 1);
}

- (NSString*)mimeTypeFor:(NSString*)path {
    // 글자 인코딩은 HTML의 <meta charset>을 따르도록 따로 지정하지 않는다.
    static NSDictionary* known = @{
        @"html" : @"text/html", @"htm" : @"text/html", @"css" : @"text/css", @"js" : @"text/javascript",
        @"mjs" : @"text/javascript", @"json" : @"application/json", @"wasm" : @"application/wasm",
        @"svg" : @"image/svg+xml",
    };
    NSString* extension = path.pathExtension.lowercaseString;
    return known[extension] ?: [UTType typeWithFilenameExtension:extension].preferredMIMEType ?: @"application/octet-stream";
}

- (void)send:(nw_connection_t)connection
      status:(NSString*)status
     headers:(NSDictionary<NSString*, NSString*>*)headers
        body:(NSData*)body
    headOnly:(BOOL)headOnly {
    NSMutableString* head = [NSMutableString stringWithFormat:@"HTTP/1.1 %@\r\n", status];
    [headers enumerateKeysAndObjectsUsingBlock:^(NSString* key, NSString* value, BOOL*) {
        [head appendFormat:@"%@: %@\r\n", key, value];
    }];
    // 파일을 고치고 새로고침하면 바로 반영되도록 캐시하지 않는다.
    [head appendFormat:@"Content-Length: %lu\r\nCache-Control: no-store\r\n"
                       @"Cross-Origin-Resource-Policy: same-origin\r\nConnection: close\r\n\r\n", body.length];
    NSMutableData* data = [[head dataUsingEncoding:NSISOLatin1StringEncoding allowLossyConversion:YES] mutableCopy];
    if (body && !headOnly) [data appendData:body];
    dispatch_data_t content = dispatch_data_create(data.bytes, data.length, nullptr, DISPATCH_DATA_DESTRUCTOR_DEFAULT);
    nw_connection_send(connection, content, NW_CONNECTION_FINAL_MESSAGE_CONTEXT, true, ^(nw_error_t) {
        nw_connection_cancel(connection);
    });
}

@end
