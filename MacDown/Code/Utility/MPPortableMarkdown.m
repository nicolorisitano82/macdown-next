//
//  MPPortableMarkdown.m
//  MacDown
//

#import "MPPortableMarkdown.h"

#import "MPMarkdownText.h"


NSString * const MPPortableMarkdownErrorDomain =
    @"com.nicolorisitano82.macdown.portable-markdown";

/// Every line of a section marker begins with this, wherever it appears.
static NSString * const kMPMarker = @"%PMD:";

/// And the file itself begins with this, version and all.
static NSString * const kMPHeader = @"%PMD-";

/// How far into a file to look for that first line. A header this far down
/// is not a header.
static const NSUInteger kMPHeaderBytes = 64;


@interface MPPortableAsset ()
@property (copy, nonatomic) NSString *identifier;
@property (copy, nonatomic) NSString *mediaType;
@property (copy, nonatomic) NSData *data;
@property (copy, nonatomic) NSString *problem;
@end

@implementation MPPortableAsset
@end


@interface MPPortableDocument ()
@property (copy, nonatomic) NSString *version;
@property (copy, nonatomic) NSArray<NSArray<NSString *> *> *metadata;
@property (copy, nonatomic) NSString *body;
@property (copy, nonatomic) NSArray<MPPortableAsset *> *assets;
@property (copy, nonatomic) NSArray<NSString *> *sectionsLeftBehind;
@end


@implementation MPPortableDocument

- (MPPortableAsset *)assetNamed:(NSString *)identifier
{
    for (MPPortableAsset *asset in self.assets)
    {
        if ([asset.identifier isEqualToString:identifier])
            return asset;
    }
    return nil;
}

- (NSString *)firstValueFor:(NSString *)key
{
    for (NSArray<NSString *> *entry in self.metadata)
    {
        if (entry.count == 2 && [entry[0] isEqualToString:key])
            return entry[1];
    }
    return nil;
}

@end


#pragma mark - Recognising one

BOOL MPIsPortableMarkdown(NSData *data)
{
    // The bytes rather than a string: a file whose text is not UTF-8 is
    // still a file that says what format it meant to be, and that is a
    // different answer from "this is not one".
    static const char header[] = "%PMD-";
    static const size_t length = sizeof(header) - 1;
    if (data.length < length + 1)
        return NO;

    const unsigned char *bytes = data.bytes;
    if (memcmp(bytes, header, length) != 0)
        return NO;

    // `%PMD-` and then a version: anything else carrying those five
    // characters at the front is not this format.
    unsigned char first = bytes[length];
    return first >= '0' && first <= '9';
}


BOOL MPIsPortableMarkdownAt(NSURL *url)
{
    if (!url.isFileURL)
        return NO;

    NSFileHandle *handle = [NSFileHandle fileHandleForReadingFromURL:url
                                                               error:NULL];
    if (!handle)
        return NO;
    NSData *head = [handle readDataOfLength:kMPHeaderBytes];
    [handle closeFile];
    return MPIsPortableMarkdown(head);
}


#pragma mark - Reading one

/// The name of the section a marker line starts, say `asset`, and what
/// follows it on that line.
static NSString *MPSectionName(NSString *line, NSString **arguments)
{
    NSString *rest = [line substringFromIndex:kMPMarker.length];
    NSRange space = [rest rangeOfCharacterFromSet:
        [NSCharacterSet whitespaceCharacterSet]];
    if (space.location == NSNotFound)
    {
        if (arguments)
            *arguments = @"";
        return [rest stringByTrimmingCharactersInSet:
            [NSCharacterSet whitespaceCharacterSet]];
    }
    if (arguments)
    {
        *arguments = [[rest substringFromIndex:space.location]
            stringByTrimmingCharactersInSet:
                [NSCharacterSet whitespaceCharacterSet]];
    }
    return [rest substringToIndex:space.location];
}


/// The lines of a section as text. Each one is written in the file with a
/// line ending after it, the last included, and a body that lost its last
/// newline on the way in is a body that grows one back on the way out.
static NSString *MPSectionText(NSArray<NSString *> *lines)
{
    if (!lines.count)
        return @"";
    return [[lines componentsJoinedByString:@"\n"] stringByAppendingString:@"\n"];
}


/// The escaping undone: a line written `\%PMD:` means `%PMD:`, and in a
/// fenced block a run of backslashes before it holds one fewer than written.
/// One rule covers both — drop a single backslash — which is what the
/// specification's two examples amount to.
static NSString *MPUnescapedBody(NSArray<NSString *> *lines)
{
    NSMutableArray<NSString *> *out =
        [NSMutableArray arrayWithCapacity:lines.count];
    for (NSString *line in lines)
    {
        NSUInteger backslashes = 0;
        while (backslashes < line.length
               && [line characterAtIndex:backslashes] == '\\')
        {
            backslashes++;
        }
        if (backslashes
                && [[line substringFromIndex:backslashes] hasPrefix:kMPMarker])
            [out addObject:[line substringFromIndex:1]];
        else
            [out addObject:line];
    }
    return MPSectionText(out);
}


/// One `key: value` line of the metadata, or nil for a line that is not one.
static NSArray<NSString *> *MPMetadataEntry(NSString *line)
{
    NSRange colon = [line rangeOfString:@":"];
    if (colon.location == NSNotFound || colon.location == 0)
        return nil;

    NSString *key = [line substringToIndex:colon.location];
    static NSCharacterSet *notAKey = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        notAKey = [[NSCharacterSet characterSetWithCharactersInString:
            @"abcdefghijklmnopqrstuvwxyz0123456789-"] invertedSet];
    });
    if ([key rangeOfCharacterFromSet:notAKey].location != NSNotFound)
        return nil;
    unichar first = [key characterAtIndex:0];
    if (first < 'a' || first > 'z')
        return nil;

    NSString *value = [[line substringFromIndex:NSMaxRange(colon)]
        stringByTrimmingCharactersInSet:
            [NSCharacterSet whitespaceCharacterSet]];
    if (!value.length)
        return nil;
    return @[key, value];
}


/// The bytes of an asset section, by what its line said they are.
static void MPDecodeAsset(MPPortableAsset *asset, NSString *encoding,
                          NSArray<NSString *> *lines)
{
    NSString *text = MPSectionText(lines);
    if ([encoding isEqualToString:@"base64"])
    {
        // Line breaks are ignored, says the specification, so they go
        // before the decoder sees them; NSData is stricter than that.
        NSString *packed = [[text componentsSeparatedByCharactersInSet:
            [NSCharacterSet whitespaceAndNewlineCharacterSet]]
            componentsJoinedByString:@""];
        // Strictly, now that the line breaks are gone: told to ignore what
        // it does not recognise, the decoder turns a section of nonsense
        // into an empty picture and says nothing about it.
        NSData *decoded = [[NSData alloc] initWithBase64EncodedString:packed
                                                              options:0];
        asset.data = decoded;
        if (!decoded)
            asset.problem = @"bad-base64";
        return;
    }
    asset.data = [text dataUsingEncoding:NSUTF8StringEncoding];
}


MPPortableDocument *MPReadPortableMarkdown(NSData *data, NSError **error)
{
    void (^fail)(MPPortableMarkdownError, NSString *) =
        ^(MPPortableMarkdownError code, NSString *why) {
        if (error)
        {
            *error = [NSError errorWithDomain:MPPortableMarkdownErrorDomain
                                         code:code
                                     userInfo:@{NSLocalizedDescriptionKey:
                                                    why}];
        }
    };

    if (!MPIsPortableMarkdown(data))
    {
        fail(MPPortableMarkdownErrorNotPortable, NSLocalizedString(
            @"This is not a Portable Markdown document: it does not open "
            @"with %PMD-.",
            @"Opening a .pmd that has no PMD header"));
        return nil;
    }

    NSString *text = [[NSString alloc] initWithData:data
                                           encoding:NSUTF8StringEncoding];
    if (!text)
    {
        fail(MPPortableMarkdownErrorNotUTF8, NSLocalizedString(
            @"This document is not written in UTF-8, which is the only "
            @"encoding Portable Markdown allows.",
            @"Opening a .pmd whose bytes are not UTF-8"));
        return nil;
    }

    // A carriage return is an error to the specification and no reason to
    // refuse somebody their document: it is taken out and the reading goes
    // on.
    text = [text stringByReplacingOccurrencesOfString:@"\r\n"
                                           withString:@"\n"];
    text = [text stringByReplacingOccurrencesOfString:@"\r" withString:@"\n"];

    NSArray<NSString *> *lines = [text componentsSeparatedByString:@"\n"];
    MPPortableDocument *document = [[MPPortableDocument alloc] init];
    document.version = [[lines.firstObject
        substringFromIndex:kMPHeader.length]
        stringByTrimmingCharactersInSet:
            [NSCharacterSet whitespaceCharacterSet]];

    NSMutableArray<NSArray<NSString *> *> *metadata = [NSMutableArray array];
    NSMutableArray<MPPortableAsset *> *assets = [NSMutableArray array];
    NSMutableArray<NSString *> *left = [NSMutableArray array];
    __block NSMutableArray<NSString *> *body = nil;

    __block NSString *section = nil;    // the one being read
    __block NSString *arguments = @"";
    __block NSMutableArray<NSString *> *content = nil;

    void (^closeSection)(void) = ^{
        if (!section)
            return;
        if ([section isEqualToString:@"meta"])
        {
            for (NSString *line in content)
            {
                NSArray<NSString *> *entry = MPMetadataEntry(line);
                if (entry)
                    [metadata addObject:entry];
            }
        }
        else if ([section isEqualToString:@"body"])
        {
            // A body written twice is a file nobody meant to write; the
            // first one is the document.
            if (!body)
                body = [content mutableCopy];
        }
        else if ([section isEqualToString:@"asset"])
        {
            NSArray<NSString *> *words = [arguments
                componentsSeparatedByCharactersInSet:
                    [NSCharacterSet whitespaceCharacterSet]];
            NSMutableArray<NSString *> *said = [NSMutableArray array];
            for (NSString *word in words)
            {
                if (word.length)
                    [said addObject:word];
            }
            if (said.count)
            {
                MPPortableAsset *asset = [[MPPortableAsset alloc] init];
                asset.identifier = said[0];
                asset.mediaType = said.count > 1 ? said[1]
                                                 : @"application/octet-stream";
                MPDecodeAsset(asset, said.count > 2 ? said[2] : @"utf8",
                              content);
                [assets addObject:asset];
            }
        }
        else if (section.length && ![section isEqualToString:@"end"]
                     && ![left containsObject:section])
        {
            [left addObject:section];
        }
        section = nil;
        content = nil;
        arguments = @"";
    };

    for (NSUInteger i = 1; i < lines.count; i++)
    {
        NSString *line = lines[i];
        if ([line hasPrefix:kMPMarker])
        {
            closeSection();
            NSString *said = @"";
            NSString *name = MPSectionName(line, &said);
            if ([name isEqualToString:@"end"])
                break;              // and whatever follows is not read
            section = name;
            arguments = said;
            content = [NSMutableArray array];
            continue;
        }
        [content addObject:line];
    }
    closeSection();

    if (!body)
    {
        fail(MPPortableMarkdownErrorNoBody, NSLocalizedString(
            @"This Portable Markdown document has no body.",
            @"Opening a .pmd with no %PMD:body section"));
        return nil;
    }

    document.metadata = metadata;
    document.assets = assets;
    document.sectionsLeftBehind = left;
    document.body = MPUnescapedBody(body);
    return document;
}


#pragma mark - Turning one into Markdown

/// A metadata value written so that YAML gives it back unchanged.
static NSString *MPYAMLValue(NSString *value)
{
    static NSCharacterSet *awkward = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        awkward = [NSCharacterSet characterSetWithCharactersInString:
            @"#:{}[],&*!|>'\"%@`"];
    });

    BOOL plain = value.length
        && [value rangeOfCharacterFromSet:awkward].location == NSNotFound
        && ![value hasPrefix:@"-"] && ![value hasPrefix:@"?"]
        && ![value hasPrefix:@" "] && ![value hasSuffix:@" "];
    if (plain)
        return value;

    NSString *escaped = [value stringByReplacingOccurrencesOfString:@"\\"
                                                         withString:@"\\\\"];
    escaped = [escaped stringByReplacingOccurrencesOfString:@"\""
                                                 withString:@"\\\""];
    return [NSString stringWithFormat:@"\"%@\"", escaped];
}


/// The metadata as front matter, in the document's own order, with a key
/// written twice becoming a list rather than two keys YAML would argue over.
static NSString *MPFrontMatter(NSArray<NSArray<NSString *> *> *metadata)
{
    if (!metadata.count)
        return @"";

    NSMutableArray<NSString *> *keys = [NSMutableArray array];
    NSMutableDictionary<NSString *, NSMutableArray<NSString *> *> *values =
        [NSMutableDictionary dictionary];
    for (NSArray<NSString *> *entry in metadata)
    {
        NSString *key = entry[0];
        if (!values[key])
        {
            values[key] = [NSMutableArray array];
            [keys addObject:key];
        }
        [values[key] addObject:entry[1]];
    }

    NSMutableString *out = [NSMutableString stringWithString:@"---\n"];
    for (NSString *key in keys)
    {
        NSArray<NSString *> *said = values[key];
        if (said.count == 1)
        {
            [out appendFormat:@"%@: %@\n", key, MPYAMLValue(said[0])];
            continue;
        }
        [out appendFormat:@"%@:\n", key];
        for (NSString *value in said)
            [out appendFormat:@"  - %@\n", MPYAMLValue(value)];
    }
    [out appendString:@"---\n\n"];
    return out;
}


NSString *MPMarkdownFromPortable(MPPortableDocument *document)
{
    NSString *body = document.body ?: @"";

    if (document.assets.count && [body containsString:@"asset:"])
    {
        static NSRegularExpression *references = nil;
        static dispatch_once_t once;
        dispatch_once(&once, ^{
            references = [NSRegularExpression regularExpressionWithPattern:
                @"asset:([a-z0-9][a-z0-9._-]*)" options:0 error:NULL];
        });

        NSArray<NSValue *> *code = MPMarkdownCodeRanges(body);
        NSMutableString *out = [body mutableCopy];
        NSArray<NSTextCheckingResult *> *found =
            [references matchesInString:body options:0
                                  range:NSMakeRange(0, body.length)];

        // Back to front, so each replacement leaves the earlier ranges
        // where they were.
        for (NSTextCheckingResult *match in found.reverseObjectEnumerator)
        {
            BOOL insideCode = NO;
            for (NSValue *value in code)
            {
                if (NSIntersectionRange(value.rangeValue, match.range).length)
                {
                    insideCode = YES;
                    break;
                }
            }
            if (insideCode)
                continue;           // a fence about `asset:` is not one

            NSString *name = [body substringWithRange:[match rangeAtIndex:1]];
            MPPortableAsset *asset = [document assetNamed:name];
            if (!asset.data.length)
                continue;           // left as written, and said so

            [out replaceCharactersInRange:match.range withString:
                [NSString stringWithFormat:@"data:%@;base64,%@",
                 asset.mediaType.length ? asset.mediaType
                                        : @"application/octet-stream",
                 [asset.data base64EncodedStringWithOptions:0]]];
        }
        body = out;
    }

    NSString *markdown = [MPFrontMatter(document.metadata)
        stringByAppendingString:body];
    if (![markdown hasSuffix:@"\n"])
        markdown = [markdown stringByAppendingString:@"\n"];
    return markdown;
}
