//
//  MPPortableMarkdown.m
//  MacDown
//

#import "MPPortableMarkdown.h"

#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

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


@interface MPPortableSection ()
@property (copy, nonatomic) NSString *name;
@property (copy, nonatomic) NSString *text;
@end

@implementation MPPortableSection
@end


@interface MPPortableKeepsakes ()
@property (copy, nonatomic) NSString *version;
@property (copy, nonatomic) NSArray<MPPortableSection *> *sections;
@property (copy, nonatomic) NSArray<MPPortableAsset *> *assets;
@property (copy, nonatomic) NSString *body;
@end

@implementation MPPortableKeepsakes
@end


@interface MPPortableWriting ()
@property (copy, nonatomic) NSData *data;
@property (copy, nonatomic) NSArray<NSString *> *addressesKept;
@property (copy, nonatomic) NSArray<NSString *> *metadataLeftOut;
@property (copy, nonatomic) NSArray<NSString *> *sectionsDropped;
@end

@implementation MPPortableWriting
@end


@interface MPPortableDocument ()
@property (copy, nonatomic) NSString *version;
@property (copy, nonatomic) NSArray<NSArray<NSString *> *> *metadata;
@property (copy, nonatomic) NSString *body;
@property (copy, nonatomic) NSArray<MPPortableAsset *> *assets;
@property (copy, nonatomic) NSArray<NSString *> *sectionsLeftBehind;
@property (strong, nonatomic) MPPortableKeepsakes *keepsakes;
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

/// How far into the bytes the header can start: a byte-order mark, and
/// whatever blank lines a tool on the way put in front of it.
static NSUInteger MPStartOfHeader(NSData *data)
{
    const unsigned char *bytes = data.bytes;
    NSUInteger at = 0;

    // A UTF-8 byte-order mark. The format says a file has none, and a
    // reader that refuses somebody their document over three invisible
    // bytes has helped nobody: the same reason the carriage returns are
    // stepped over rather than complained about.
    if (data.length >= 3 && bytes[0] == 0xEF && bytes[1] == 0xBB
            && bytes[2] == 0xBF)
        at = 3;

    while (at < data.length && at < 64
           && (bytes[at] == ' ' || bytes[at] == '\t'
               || bytes[at] == '\n' || bytes[at] == '\r'))
        at++;
    return at;
}


BOOL MPIsPortableMarkdown(NSData *data)
{
    // The bytes rather than a string: a file whose text is not UTF-8 is
    // still a file that says what format it meant to be, and that is a
    // different answer from "this is not one".
    static const char header[] = "%PMD-";
    static const size_t length = sizeof(header) - 1;

    NSUInteger at = MPStartOfHeader(data);
    if (data.length < at + length + 1)
        return NO;

    const unsigned char *bytes = data.bytes;
    if (memcmp(bytes + at, header, length) != 0)
        return NO;

    // `%PMD-` and then a version: anything else carrying those five
    // characters at the front is not this format.
    unsigned char first = bytes[at + length];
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

    // Whatever sits in front of the header — a byte-order mark, a blank
    // line — is not part of the document.
    NSRange header = [text rangeOfString:kMPHeader];
    if (header.location != NSNotFound && header.location > 0)
        text = [text substringFromIndex:header.location];

    NSArray<NSString *> *lines = [text componentsSeparatedByString:@"\n"];
    MPPortableDocument *document = [[MPPortableDocument alloc] init];
    document.version = [[lines.firstObject
        substringFromIndex:kMPHeader.length]
        stringByTrimmingCharactersInSet:
            [NSCharacterSet whitespaceCharacterSet]];

    NSMutableArray<NSArray<NSString *> *> *metadata = [NSMutableArray array];
    NSMutableArray<MPPortableAsset *> *assets = [NSMutableArray array];
    NSMutableArray<NSString *> *left = [NSMutableArray array];
    NSMutableArray<MPPortableSection *> *kept = [NSMutableArray array];
    __block NSMutableArray<NSString *> *body = nil;

    __block NSString *section = nil;    // the one being read
    __block NSString *marker = nil;     // its line, word for word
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
        else if (section.length && ![section isEqualToString:@"end"])
        {
            // Kept word for word: what this application has no opinion
            // about it has no business rewriting either.
            MPPortableSection *keepsake = [[MPPortableSection alloc] init];
            keepsake.name = section;
            keepsake.text = [marker stringByAppendingString:
                content.count ? [@"\n" stringByAppendingString:
                                     MPSectionText(content)] : @"\n"];
            [kept addObject:keepsake];
            if (![left containsObject:section])
                [left addObject:section];
        }
        section = nil;
        marker = nil;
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
            marker = line;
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

    MPPortableKeepsakes *keepsakes = [[MPPortableKeepsakes alloc] init];
    keepsakes.version = document.version;
    keepsakes.sections = kept;
    keepsakes.assets = assets;
    keepsakes.body = document.body;
    document.keepsakes = keepsakes;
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


#pragma mark - Writing one

/// The escaping put back: a line that would read as a section marker is
/// written with one backslash more than it has.
static NSString *MPEscapedBody(NSString *body)
{
    NSMutableArray<NSString *> *out = [NSMutableArray array];
    for (NSString *line in [body componentsSeparatedByString:@"\n"])
    {
        NSUInteger backslashes = 0;
        while (backslashes < line.length
               && [line characterAtIndex:backslashes] == '\\')
        {
            backslashes++;
        }
        if ([[line substringFromIndex:backslashes] hasPrefix:kMPMarker])
            [out addObject:[@"\\" stringByAppendingString:line]];
        else
            [out addObject:line];
    }
    return [out componentsJoinedByString:@"\n"];
}


/// A name an asset can be called by: lowercase, and nothing in it that the
/// format would refuse.
static NSString *MPAssetIdentifier(NSString *name,
                                   NSSet<NSString *> *taken)
{
    NSMutableString *slug = [NSMutableString string];
    for (NSUInteger i = 0; i < name.length; i++)
    {
        unichar c = [name.lowercaseString characterAtIndex:i];
        BOOL fits = (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9')
            || c == '.' || c == '_' || c == '-';
        [slug appendFormat:@"%C", fits ? c : (unichar)'-'];
    }
    // It has to start with a letter or a digit.
    while (slug.length)
    {
        unichar c = [slug characterAtIndex:0];
        if ((c >= 'a' && c <= 'z') || (c >= '0' && c <= '9'))
            break;
        [slug deleteCharactersInRange:NSMakeRange(0, 1)];
    }
    if (!slug.length)
        [slug setString:@"asset"];

    NSString *candidate = slug;
    NSUInteger attempt = 2;
    while ([taken containsObject:candidate])
        candidate = [NSString stringWithFormat:@"%@-%lu", slug,
                     (unsigned long)attempt++];
    return candidate;
}


/// What kind of file that is, asked of the system rather than of a list.
static NSString *MPMediaTypeForFile(NSURL *file)
{
    UTType *type = nil;
    [file getResourceValue:&type forKey:NSURLContentTypeKey error:NULL];
    if (!type)
        type = [UTType typeWithFilenameExtension:file.pathExtension];
    return type.preferredMIMEType ?: @"application/octet-stream";
}


/// The bytes behind a `data:` URL, and what it says they are.
static NSData *MPDataFromDataURL(NSString *url, NSString **mediaType)
{
    NSRange comma = [url rangeOfString:@","];
    if (![url hasPrefix:@"data:"] || comma.location == NSNotFound)
        return nil;

    NSString *head = [url substringWithRange:NSMakeRange(5,
        comma.location - 5)];
    NSString *payload = [url substringFromIndex:NSMaxRange(comma)];
    BOOL base64 = [head hasSuffix:@";base64"];
    if (base64)
        head = [head substringToIndex:head.length - @";base64".length];

    NSString *kind = head.length ? [head componentsSeparatedByString:@";"][0]
                                 : @"text/plain";
    if (mediaType)
        *mediaType = kind;

    if (base64)
    {
        return [[NSData alloc] initWithBase64EncodedString:payload
            options:NSDataBase64DecodingIgnoreUnknownCharacters];
    }
    NSString *text = [payload stringByRemovingPercentEncoding] ?: payload;
    return [text dataUsingEncoding:NSUTF8StringEncoding];
}


/// base64 in lines a text editor can live with. The format ignores the
/// line breaks, and a file nobody can scroll through is not a text file.
static NSString *MPWrapped(NSString *base64)
{
    static const NSUInteger width = 76;
    NSMutableArray<NSString *> *lines = [NSMutableArray array];
    for (NSUInteger i = 0; i < base64.length; i += width)
    {
        [lines addObject:[base64 substringWithRange:NSMakeRange(i,
            MIN(width, base64.length - i))]];
    }
    return [lines componentsJoinedByString:@"\n"];
}


/// Whether those bytes can be written as text in an asset section: valid
/// UTF-8, and no line in them that would read as a marker.
static NSString *MPAssetAsText(NSData *data, NSString *mediaType)
{
    BOOL textual = [mediaType isEqualToString:@"image/svg+xml"]
        || [mediaType hasPrefix:@"text/"];
    if (!textual)
        return nil;

    NSString *text = [[NSString alloc] initWithData:data
                                           encoding:NSUTF8StringEncoding];
    if (!text)
        return nil;
    for (NSString *line in [text componentsSeparatedByString:@"\n"])
    {
        // An asset section has no escaping of its own, so a line like this
        // would end the section where it stands.
        if ([line hasPrefix:kMPMarker])
            return nil;
    }
    return text;
}


/// One metadata entry from a front-matter line, or nil with the line.
static NSArray<NSString *> *MPMetadataFromFrontMatterLine(NSString *line,
                                                          NSString *key)
{
    NSString *trimmed = [line stringByTrimmingCharactersInSet:
        [NSCharacterSet whitespaceCharacterSet]];
    NSString *value = key ? trimmed : nil;

    if (key)
    {
        if (![value hasPrefix:@"- "])
            return nil;
        value = [value substringFromIndex:2];
    }
    else
    {
        NSRange colon = [trimmed rangeOfString:@":"];
        if (colon.location == NSNotFound || colon.location == 0)
            return nil;
        key = [trimmed substringToIndex:colon.location];
        value = [[trimmed substringFromIndex:NSMaxRange(colon)]
            stringByTrimmingCharactersInSet:
                [NSCharacterSet whitespaceCharacterSet]];
    }

    // The format's keys are lowercase with dashes; `Title` and `my_key` are
    // the two ways a front matter usually differs, and both convert.
    key = [key.lowercaseString stringByReplacingOccurrencesOfString:@"_"
                                                         withString:@"-"];
    NSArray<NSString *> *entry = MPMetadataEntry(
        [NSString stringWithFormat:@"%@: %@", key, value]);
    if (!entry)
        return nil;

    // A value YAML would have quoted comes back without its quotes.
    NSString *written = entry[1];
    if (written.length > 1
            && (([written hasPrefix:@"\""] && [written hasSuffix:@"\""])
                || ([written hasPrefix:@"'"] && [written hasSuffix:@"'"])))
    {
        written = [written substringWithRange:NSMakeRange(1,
            written.length - 2)];
        written = [written stringByReplacingOccurrencesOfString:@"\\\""
                                                     withString:@"\""];
        written = [written stringByReplacingOccurrencesOfString:@"\\\\"
                                                     withString:@"\\"];
    }
    return written.length ? @[entry[0], written] : nil;
}


/** The faces a document carries when it brings none of its own.
 *
 * A file with no font inside it does not lay out at all: the reference
 * implementation answers `no-font` and draws no page, so a reader of the
 * format is shown nothing. These are the five the format's own compiler
 * embeds — Noto Serif and Noto Sans Mono, cut down to Latin text — carried
 * in the bundle and written into every document that has no style of its
 * own. Each entry is the asset's name, its family, its weight and its
 * slant.
 */
static NSArray<NSArray<NSString *> *> *MPBuiltInFaces(void)
{
    return @[
        @[@"serif-regular",     @"Noto Serif",     @"400", @"normal"],
        @[@"serif-italic",      @"Noto Serif",     @"400", @"italic"],
        @[@"serif-bold",        @"Noto Serif",     @"700", @"normal"],
        @[@"serif-bold-italic", @"Noto Serif",     @"700", @"italic"],
        @[@"mono-regular",      @"Noto Sans Mono", @"400", @"normal"],
    ];
}

/// The file of a built-in face, or nil where the bundle has none — the
/// command line tools that use this reader have no resources of their own.
static NSData *MPBuiltInFaceData(NSString *name)
{
    NSURL *file = [[NSBundle mainBundle] URLForResource:name
                                          withExtension:@"ttf"
                                           subdirectory:@"Portable/fonts"];
    if (!file)
    {
        // The probes and the control suite run outside the application and
        // have no resources of their own: they say where the faces are.
        NSString *folder = NSProcessInfo.processInfo
            .environment[@"MACDOWN_PORTABLE_FONTS"];
        if (folder.length)
        {
            file = [[NSURL fileURLWithPath:folder]
                URLByAppendingPathComponent:
                    [name stringByAppendingPathExtension:@"ttf"]];
        }
    }
    return file ? [NSData dataWithContentsOfURL:file] : nil;
}

/** The style a document is given when it has none, and the faces it names.
 *
 * Word for word the one the format's compiler writes, so that a document
 * written here and the same text compiled by the reference implementation
 * are laid out the same way: the page number at the foot, the text at
 * 10.5 points, and the few rules that make a heading and a quotation look
 * like one. The asset sections for the faces are added to `assets`.
 */
static NSString *MPBuiltInStyle(NSMutableArray<NSString *> *assets,
                                NSMutableSet<NSString *> *taken)
{
    NSMutableString *faces = [NSMutableString string];
    NSMutableArray<NSString *> *written = [NSMutableArray array];
    for (NSArray<NSString *> *face in MPBuiltInFaces())
    {
        NSData *data = MPBuiltInFaceData(face[0]);
        if (!data.length)
            continue;
        NSString *identifier = face[0];
        if ([taken containsObject:identifier])
            identifier = MPAssetIdentifier(identifier, taken);
        [taken addObject:identifier];
        [faces appendFormat:@"\n@font-face { font-family: \"%@\"; "
                            @"src: url(asset:%@); font-weight: %@; "
                            @"font-style: %@; }",
                            face[1], identifier, face[2], face[3]];
        [written addObject:[NSString stringWithFormat:
            @"%@asset %@ font/ttf base64\n%@\n", kMPMarker, identifier,
            MPWrapped([data base64EncodedStringWithOptions:0])]];
    }
    if (!written.count)
        return nil;         // no faces, so no style that names any

    [assets addObjectsFromArray:written];
    return [NSString stringWithFormat:
        @"%@style\n"
        @"/* Fonts: Noto Serif and Noto Sans Mono, subsets for Latin text.\n"
        @"   Copyright 2022 The Noto Project Authors "
        @"(https://github.com/notofonts/latin-greek-cyrillic).\n"
        @"   Licensed under the SIL Open Font License, Version 1.1: "
        @"https://openfontlicense.org */%@\n"
        @"\n"
        @"@page { @bottom-center { content: counter(page) \" / \" "
        @"counter(pages); font-size: 9pt; color: #666; } }\n"
        @"\n"
        @"body { font-family: \"Noto Serif\"; font-size: 10.5pt; "
        @"line-height: 1.45; }\n"
        @"h2 { border-bottom: 0.5pt solid #999; padding-bottom: 2pt; }\n"
        @"blockquote { color: #444; border-inline-start: 2pt solid #bbb; "
        @"padding-inline-start: 10pt; margin-inline-start: 0; }\n"
        @"note { border-inline-start: 2pt solid #2e6e5a; padding: 6pt 10pt; "
        @"background-color: #eef5f2; }\n"
        @"note.warning, note.caution { border-inline-start: 2pt solid "
        @"#a4372d; background-color: #f8eeec; }\n"
        @"footnote { font-size: 0.9em; }\n"
        @"a { color: #1a4f8b; }\n"
        @"th { border-bottom: 0.75pt solid #333; }\n"
        @"td { border-bottom: 0.5pt solid #ccc; }\n"
        @"pre, code { font-family: \"Noto Sans Mono\"; font-size: 0.9em; "
        @"font-weight: 400; font-style: normal; }\n"
        @"pre { background-color: #f3f3f0; padding: 6pt 8pt; "
        @"line-height: 1.3; }\n", kMPMarker, faces];
}


MPPortableWriting *MPWritePortableMarkdown(NSString *markdown,
                                            NSURL *documentURL,
                                            MPPortableKeepsakes *kept)
{
    markdown = markdown ?: @"";
    MPPortableWriting *writing = [[MPPortableWriting alloc] init];
    NSMutableArray<NSArray<NSString *> *> *metadata = [NSMutableArray array];
    NSMutableArray<NSString *> *leftOut = [NSMutableArray array];

    // The front matter, if the document opens with one, in the order it is
    // written: the format keeps that order and so does this.
    NSString *body = markdown;
    if ([markdown hasPrefix:@"---\n"])
    {
        NSArray<NSString *> *lines =
            [markdown componentsSeparatedByString:@"\n"];
        NSUInteger end = NSNotFound;
        for (NSUInteger i = 1; i < lines.count; i++)
        {
            if ([lines[i] isEqualToString:@"---"]
                    || [lines[i] isEqualToString:@"..."])
            {
                end = i;
                break;
            }
        }
        if (end != NSNotFound)
        {
            NSString *underKey = nil;
            for (NSUInteger i = 1; i < end; i++)
            {
                NSString *line = lines[i];
                if (![line stringByTrimmingCharactersInSet:
                        [NSCharacterSet whitespaceCharacterSet]].length)
                    continue;

                BOOL indented = [line hasPrefix:@" "]
                    || [line hasPrefix:@"\t"];
                NSArray<NSString *> *entry =
                    MPMetadataFromFrontMatterLine(line, underKey);
                if (!entry && underKey && !indented)
                {
                    underKey = nil;     // the list ended; read it as a key
                    entry = MPMetadataFromFrontMatterLine(line, nil);
                }
                if (!entry && indented)
                {
                    // A map inside a map: PMD's metadata is one line per
                    // entry and has nowhere to put this.
                    underKey = nil;
                    [leftOut addObject:line];
                    continue;
                }
                if (entry)
                {
                    [metadata addObject:entry];
                    continue;
                }

                // `author:` with its values on the lines below it.
                NSString *trimmed = [line stringByTrimmingCharactersInSet:
                    [NSCharacterSet whitespaceCharacterSet]];
                if ([trimmed hasSuffix:@":"] && trimmed.length > 1)
                {
                    underKey = [trimmed substringToIndex:trimmed.length - 1];
                    continue;
                }
                underKey = nil;
                [leftOut addObject:line];
            }
            NSArray<NSString *> *rest = [lines
                subarrayWithRange:NSMakeRange(end + 1,
                                              lines.count - end - 1)];
            body = [rest componentsJoinedByString:@"\n"];
            while ([body hasPrefix:@"\n"])
                body = [body substringFromIndex:1];
        }
    }

    // The pictures, each one written into the file and pointed at.
    NSMutableArray<NSString *> *addresses = [NSMutableArray array];
    NSMutableArray<NSString *> *sections = [NSMutableArray array];
    NSMutableDictionary<NSString *, NSString *> *bySource =
        [NSMutableDictionary dictionary];
    NSMutableSet<NSString *> *taken = [NSMutableSet set];
    NSMutableString *out = [body mutableCopy];

    // Back to front, so each replacement leaves the earlier ranges valid.
    NSArray<NSValue *> *places = MPMarkdownImageDestinations(body);
    for (NSValue *place in places.reverseObjectEnumerator)
    {
        NSRange range = place.rangeValue;
        NSString *destination = [body substringWithRange:range];
        if ([destination hasPrefix:@"asset:"] || [destination hasPrefix:@"#"])
            continue;

        NSString *lower = destination.lowercaseString;
        if ([lower hasPrefix:@"http://"] || [lower hasPrefix:@"https://"]
                || [lower hasPrefix:@"//"])
        {
            if (![addresses containsObject:destination])
                [addresses insertObject:destination atIndex:0];
            continue;           // an address stays an address, and is said
        }

        NSData *data = nil;
        NSString *mediaType = nil;
        NSString *source = destination;
        NSString *name = nil;

        if ([lower hasPrefix:@"data:"])
        {
            data = MPDataFromDataURL(destination, &mediaType);
            source = [destination substringToIndex:MIN(destination.length,
                                                       256u)];
            name = @"picture";
        }
        else
        {
            NSString *path = [destination stringByRemovingPercentEncoding]
                ?: destination;
            NSURL *file = [path hasPrefix:@"/"]
                ? [NSURL fileURLWithPath:path]
                : [NSURL URLWithString:
                       [path stringByAddingPercentEncodingWithAllowedCharacters:
                           [NSCharacterSet URLPathAllowedCharacterSet]] ?: path
                   relativeToURL:documentURL];
            file = file.URLByStandardizingPath.absoluteURL;
            if (!file.isFileURL)
                continue;
            data = [NSData dataWithContentsOfURL:file];
            if (!data)
                continue;       // not there: the link stays as written
            mediaType = MPMediaTypeForFile(file);
            source = file.path;
            name = file.lastPathComponent;
        }
        if (!data.length)
            continue;

        NSString *identifier = bySource[source];
        if (!identifier)
        {
            // The same bytes as one the file already had: it goes back
            // under its own name, so a document read and written again is
            // the file it was.
            for (MPPortableAsset *asset in kept.assets)
            {
                if ([asset.data isEqualToData:data]
                        && ![taken containsObject:asset.identifier])
                {
                    identifier = asset.identifier;
                    mediaType = asset.mediaType.length ? asset.mediaType
                                                        : mediaType;
                    break;
                }
            }
            if (!identifier)
                identifier = MPAssetIdentifier(name, taken);
            [taken addObject:identifier];
            bySource[source] = identifier;

            NSString *text = MPAssetAsText(data, mediaType);
            NSString *section = text
                ? [NSString stringWithFormat:@"%@asset %@ %@ utf8\n%@",
                   kMPMarker, identifier, mediaType, text]
                : [NSString stringWithFormat:@"%@asset %@ %@ base64\n%@\n",
                   kMPMarker, identifier, mediaType,
                   MPWrapped([data base64EncodedStringWithOptions:0])];
            if (![section hasSuffix:@"\n"])
                section = [section stringByAppendingString:@"\n"];
            [sections insertObject:section atIndex:0];
        }
        [out replaceCharactersInRange:range withString:
            [@"asset:" stringByAppendingString:identifier]];
    }
    body = out;

    // A layout and a signature are about a body. Once the text has moved,
    // they describe something that is not there any more.
    NSMutableArray<NSString *> *dropped = [NSMutableArray array];
    NSString *(^ended)(NSString *) = ^NSString *(NSString *text) {
        return (!text.length || [text hasSuffix:@"\n"])
            ? text : [text stringByAppendingString:@"\n"];
    };
    BOOL bodyIsAsItWasRead = kept.body
        && [ended(kept.body) isEqualToString:ended(body)];

    NSMutableString *file = [NSMutableString stringWithFormat:@"%@%@\n",
        kMPHeader, kept.version.length ? kept.version : @"0.1"];
    [file appendFormat:@"%@meta\n", kMPMarker];
    for (NSArray<NSString *> *entry in metadata)
        [file appendFormat:@"%@: %@\n", entry[0], entry[1]];

    [file appendFormat:@"%@body\n", kMPMarker];
    NSString *escaped = MPEscapedBody(body);
    [file appendString:escaped];
    if (escaped.length && ![escaped hasSuffix:@"\n"])
        [file appendString:@"\n"];

    // The order the format asks for: style, then the assets, then the rest.
    void (^appendKept)(NSArray<NSString *> *) = ^(NSArray<NSString *> *names) {
        for (MPPortableSection *section in kept.sections)
        {
            if (![names containsObject:section.name])
                continue;
            BOOL aboutTheBody = [section.name isEqualToString:@"layout"]
                || [section.name isEqualToString:@"signature"];
            if (aboutTheBody && !bodyIsAsItWasRead)
            {
                if (![dropped containsObject:section.name])
                    [dropped addObject:section.name];
                continue;
            }
            [file appendString:section.text];
        }
    };
    // What the kept sections point at. A style names the faces the text is
    // set in, and those are assets like any other: written out again here,
    // or the document comes back with its fonts gone and no page at all.
    for (MPPortableAsset *asset in kept.assets)
    {
        if ([taken containsObject:asset.identifier] || !asset.data.length)
            continue;
        BOOL named = NO;
        NSString *reference = [@"asset:" stringByAppendingString:
                               asset.identifier];
        for (MPPortableSection *section in kept.sections)
        {
            if ([section.text rangeOfString:reference].location != NSNotFound)
            {
                named = YES;
                break;
            }
        }
        if (!named)
            continue;
        [taken addObject:asset.identifier];
        NSString *text = MPAssetAsText(asset.data, asset.mediaType);
        [sections addObject:text
            ? [NSString stringWithFormat:@"%@asset %@ %@ utf8\n%@",
               kMPMarker, asset.identifier, asset.mediaType, text]
            : [NSString stringWithFormat:@"%@asset %@ %@ base64\n%@\n",
               kMPMarker, asset.identifier, asset.mediaType,
               MPWrapped([asset.data base64EncodedStringWithOptions:0])]];
    }

    // A document that brings no style of its own is given the one the
    // format's compiler writes, with the faces it names inside it. Without
    // a face a file has no layout, and a reader of it sees an empty page.
    BOOL hasStyle = NO;
    for (MPPortableSection *section in kept.sections)
        if ([section.name isEqualToString:@"style"])
            hasStyle = YES;
    if (!hasStyle)
    {
        NSString *style = MPBuiltInStyle(sections, taken);
        if (style)
            [file appendString:style];
    }

    appendKept(@[@"style"]);
    for (NSString *section in sections)
        [file appendString:section];
    appendKept(@[@"layout", @"form", @"comments", @"signature"]);

    NSMutableArray<NSString *> *others = [NSMutableArray array];
    for (MPPortableSection *section in kept.sections)
    {
        if (![@[@"style", @"layout", @"form", @"comments", @"signature"]
                containsObject:section.name])
            [others addObject:section.name];
    }
    appendKept(others);

    [file appendFormat:@"%@end\n", kMPMarker];

    writing.data = [file dataUsingEncoding:NSUTF8StringEncoding];
    writing.addressesKept = addresses;
    writing.metadataLeftOut = leftOut;
    writing.sectionsDropped = dropped;
    return writing;
}
