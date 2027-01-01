//
//  MPPortableMarkdownTests.m
//  MacDownTests
//
//  Reading a .pmd: what comes out of it, and what is left in the file.
//

#import <XCTest/XCTest.h>
#import <WebKit/WebKit.h>

#import "MPDocument.h"
#import "MPPortableMarkdown.h"


@interface MPDocument (PortableTesting)
@property (assign, nonatomic) BOOL readOnly;
@property (readonly, nonatomic) BOOL writesPortableMarkdown;
@property (nonatomic) BOOL askingAboutTheFile;
- (IBAction)writeAsPortableMarkdown:(id)sender;
- (IBAction)writeAsMarkdown:(id)sender;
- (void)fileChangedOutside;
- (NSString *)textAsShownFor:(NSString *)contents;
@property (unsafe_unretained) IBOutlet NSTextView *editor;
@property (strong, nonatomic) WKWebView *preview;
- (void)showPortablePages;
- (BOOL)scrollPreviewToEditorTop;
@property (copy, nonatomic) NSArray<NSString *> *portableWords;
@end


/// The one-by-one PNG, as a .pmd would carry it.
static NSString * const kMPPixel =
    @"iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAE"
    @"hQGAhKmMIQAAAABJRU5ErkJggg==";


@interface MPPortableMarkdownTests : XCTestCase
@end

@implementation MPPortableMarkdownTests

- (NSData *)dataOf:(NSString *)text
{
    return [text dataUsingEncoding:NSUTF8StringEncoding];
}

- (MPPortableDocument *)read:(NSString *)text
{
    NSError *error = nil;
    MPPortableDocument *document = MPReadPortableMarkdown([self dataOf:text],
                                                          &error);
    XCTAssertNotNil(document, @"%@", error.localizedDescription);
    return document;
}


#pragma mark - Telling one from anything else

- (void)testTheFirstLineIsWhatSaysItIsOne
{
    XCTAssertTrue(MPIsPortableMarkdown([self dataOf:
        @"%PMD-0.1\n%PMD:body\nciao\n%PMD:end\n"]));
    XCTAssertTrue(MPIsPortableMarkdown([self dataOf:@"%PMD-1.0\n"]));
}

- (void)testMarkdownIsNotPortableMarkdown
{
    XCTAssertFalse(MPIsPortableMarkdown([self dataOf:
        @"# Un titolo\n\nDel testo.\n"]));
    XCTAssertFalse(MPIsPortableMarkdown([self dataOf:@"%PMD\n"]));
    XCTAssertFalse(MPIsPortableMarkdown([self dataOf:@"%PMD-x\n"]));
    XCTAssertFalse(MPIsPortableMarkdown([NSData data]));
}

- (void)testSomethingElseCalledPmdIsNotOne
{
    // .pmd is also Adobe PageMaker's, and a PageMaker file does not open
    // with that line: this is why the line is what decides.
    char bytes[] = {0x00, 0x01, 0x02, 'P', 'M', 'D', 0x00, 0x7F};
    XCTAssertFalse(MPIsPortableMarkdown([NSData dataWithBytes:bytes
                                                       length:sizeof(bytes)]));
}


#pragma mark - What a document holds

- (void)testTheExampleFromTheSpecification
{
    MPPortableDocument *document = [self read:
        @"%PMD-0.1\n%PMD:meta\ntitle: Example\n%PMD:body\n# Example\n\n"
        @"Hello.\n%PMD:end\n"];
    XCTAssertEqualObjects(document.version, @"0.1");
    XCTAssertEqualObjects([document firstValueFor:@"title"], @"Example");
    XCTAssertEqualObjects(document.body, @"# Example\n\nHello.\n");
    XCTAssertEqual(document.assets.count, 0u);
    XCTAssertEqual(document.sectionsLeftBehind.count, 0u);
}

- (void)testMetadataKeepsItsOrderAndItsRepeats
{
    MPPortableDocument *document = [self read:
        @"%PMD-0.1\n%PMD:meta\ntitle: Verbale\nauthor: Ada\nauthor: Grace\n"
        @"date: 2026-10-05\n%PMD:body\nciao\n%PMD:end\n"];
    NSArray *expected = @[@[@"title", @"Verbale"], @[@"author", @"Ada"],
                          @[@"author", @"Grace"], @[@"date", @"2026-10-05"]];
    XCTAssertEqualObjects(document.metadata, expected);
    XCTAssertEqualObjects([document firstValueFor:@"author"], @"Ada");
    XCTAssertNil([document firstValueFor:@"lang"]);
}

- (void)testALineThatIsNotMetadataIsNotRead
{
    MPPortableDocument *document = [self read:
        @"%PMD-0.1\n%PMD:meta\nsenza due punti\nTitle: maiuscola\n"
        @"vuoto:   \n: niente chiave\nkeyword: vero\n"
        @"%PMD:body\nciao\n%PMD:end\n"];
    XCTAssertEqualObjects(document.metadata, (@[@[@"keyword", @"vero"]]));
}

- (void)testAValueKeepsTheColonsInside
{
    MPPortableDocument *document = [self read:
        @"%PMD-0.1\n%PMD:meta\nsubject: Di questo: e di quello\n"
        @"%PMD:body\nciao\n%PMD:end\n"];
    XCTAssertEqualObjects([document firstValueFor:@"subject"],
                          @"Di questo: e di quello");
}

- (void)testTheBodyKeepsItsOwnBlankLines
{
    MPPortableDocument *document = [self read:
        @"%PMD-0.1\n%PMD:meta\n%PMD:body\nuno\n\n\ndue\n%PMD:end\n"];
    XCTAssertEqualObjects(document.body, @"uno\n\n\ndue\n");
}

- (void)testAnEscapedMarkerComesBackAsAMarker
{
    MPPortableDocument *document = [self read:
        @"%PMD-0.1\n%PMD:body\n\\%PMD:end\n```\n\\\\%PMD:end\n```\n"
        @"%PMD:end\n"];
    // One backslash fewer, which is the rule for both halves of it.
    XCTAssertEqualObjects(document.body,
                          @"%PMD:end\n```\n\\%PMD:end\n```\n");
}

- (void)testWhateverFollowsTheEndIsNotRead
{
    MPPortableDocument *document = [self read:
        @"%PMD-0.1\n%PMD:body\nciao\n%PMD:end\nquesto non c'è\n"];
    XCTAssertEqualObjects(document.body, @"ciao\n");
}

- (void)testTheSectionsThatStayInTheFileAreNamed
{
    MPPortableDocument *document = [self read:
        @"%PMD-0.1\n%PMD:meta\ntitle: T\n%PMD:body\nciao\n"
        @"%PMD:style\npage { size: a4 }\n"
        @"%PMD:layout\nversion 1\n"
        @"%PMD:signature ed25519\nxxx\n%PMD:end\n"];
    XCTAssertEqualObjects(document.sectionsLeftBehind,
                          (@[@"style", @"layout", @"signature"]));
    XCTAssertEqualObjects(document.body, @"ciao\n");
}


#pragma mark - The pictures written inside it

- (void)testABase64AssetIsDecoded
{
    MPPortableDocument *document = [self read:[NSString stringWithFormat:
        @"%%PMD-0.1\n%%PMD:body\n![x](asset:pixel)\n"
        @"%%PMD:asset pixel image/png base64\n%@\n%%PMD:end\n", kMPPixel]];
    XCTAssertEqual(document.assets.count, 1u);

    MPPortableAsset *asset = [document assetNamed:@"pixel"];
    XCTAssertEqualObjects(asset.mediaType, @"image/png");
    XCTAssertNil(asset.problem);
    const unsigned char *bytes = asset.data.bytes;
    XCTAssertEqual(asset.data.length, 70u);
    XCTAssertEqual(bytes[0], 0x89);
    XCTAssertEqual(bytes[1], 'P');
    XCTAssertEqual(bytes[2], 'N');
    XCTAssertEqual(bytes[3], 'G');
}

- (void)testBase64BrokenOverLinesIsStillBase64
{
    NSString *half = [kMPPixel substringToIndex:40];
    NSString *rest = [kMPPixel substringFromIndex:40];
    MPPortableDocument *document = [self read:[NSString stringWithFormat:
        @"%%PMD-0.1\n%%PMD:body\nciao\n"
        @"%%PMD:asset pixel image/png base64\n%@\n%@\n%%PMD:end\n",
        half, rest]];
    XCTAssertEqual([document assetNamed:@"pixel"].data.length, 70u);
}

- (void)testAnAssetWrittenAsTextIsItsText
{
    MPPortableDocument *document = [self read:
        @"%PMD-0.1\n%PMD:body\nciao\n"
        @"%PMD:asset schema image/svg+xml utf8\n<svg></svg>\n%PMD:end\n"];
    MPPortableAsset *asset = [document assetNamed:@"schema"];
    XCTAssertEqualObjects([[NSString alloc] initWithData:asset.data
        encoding:NSUTF8StringEncoding], @"<svg></svg>\n");
}

- (void)testBase64ThatDoesNotDecodeSaysSo
{
    MPPortableDocument *document = [self read:
        @"%PMD-0.1\n%PMD:body\nciao\n"
        @"%PMD:asset rotto image/png base64\n!!!!\n%PMD:end\n"];
    MPPortableAsset *asset = [document assetNamed:@"rotto"];
    XCTAssertNotNil(asset);
    XCTAssertEqualObjects(asset.problem, @"bad-base64");
    XCTAssertEqual(asset.data.length, 0u);
}


#pragma mark - What stops it, and what does not

- (void)testCarriageReturnsDoNotStopIt
{
    // An error to the specification, and no reason to refuse somebody
    // their document.
    MPPortableDocument *document = [self read:
        @"%PMD-0.1\r\n%PMD:meta\r\ntitle: T\r\n%PMD:body\r\nciao\r\n"
        @"%PMD:end\r\n"];
    XCTAssertEqualObjects([document firstValueFor:@"title"], @"T");
    XCTAssertEqualObjects(document.body, @"ciao\n");
}

- (void)testAByteOrderMarkInFrontOfItIsSteppedOver
{
    // The format says a file has none. One that has it anyway is still
    // somebody's document, and three invisible bytes are no reason to
    // refuse it.
    NSMutableData *data = [NSMutableData dataWithBytes:"\xEF\xBB\xBF"
                                                length:3];
    [data appendData:[self dataOf:
        @"%PMD-0.1\n%PMD:meta\ntitle: T\n%PMD:body\nciao\n%PMD:end\n"]];
    XCTAssertTrue(MPIsPortableMarkdown(data));

    NSError *error = nil;
    MPPortableDocument *document = MPReadPortableMarkdown(data, &error);
    XCTAssertNotNil(document, @"%@", error);
    XCTAssertEqualObjects(document.version, @"0.1");
    XCTAssertEqualObjects([document firstValueFor:@"title"], @"T");
    XCTAssertEqualObjects(document.body, @"ciao\n");
}

- (void)testBlankLinesInFrontOfItAreSteppedOverToo
{
    MPPortableDocument *document = [self read:
        @"\n\n  \n%PMD-0.1\n%PMD:body\nciao\n%PMD:end\n"];
    XCTAssertEqualObjects(document.body, @"ciao\n");
}

- (void)testSomethingThatIsNotPortableMarkdownSaysSo
{
    NSError *error = nil;
    XCTAssertNil(MPReadPortableMarkdown([self dataOf:@"# Solo Markdown\n"],
                                        &error));
    XCTAssertEqual(error.code, MPPortableMarkdownErrorNotPortable);
    XCTAssertTrue(error.localizedDescription.length > 0);
}

- (void)testADocumentWithNoBodySaysSo
{
    NSError *error = nil;
    XCTAssertNil(MPReadPortableMarkdown([self dataOf:
        @"%PMD-0.1\n%PMD:meta\ntitle: T\n%PMD:end\n"], &error));
    XCTAssertEqual(error.code, MPPortableMarkdownErrorNoBody);
}

- (void)testBytesThatAreNotUTF8SaySo
{
    NSMutableData *data = [[self dataOf:@"%PMD-0.1\n%PMD:body\n"] mutableCopy];
    char invalid[] = {(char)0xC3, (char)0x28, '\n'};
    [data appendBytes:invalid length:sizeof(invalid)];
    NSError *error = nil;
    XCTAssertNil(MPReadPortableMarkdown(data, &error));
    XCTAssertEqual(error.code, MPPortableMarkdownErrorNotUTF8);
}


#pragma mark - The Markdown that comes out

- (void)testTheMetadataBecomesFrontMatter
{
    MPPortableDocument *document = [self read:
        @"%PMD-0.1\n%PMD:meta\ntitle: Verbale\nauthor: Ada\nauthor: Grace\n"
        @"%PMD:body\n# Verbale\n%PMD:end\n"];
    XCTAssertEqualObjects(MPMarkdownFromPortable(document),
        @"---\ntitle: Verbale\nauthor:\n  - Ada\n  - Grace\n---\n\n"
        @"# Verbale\n");
}

- (void)testAValueYAMLWouldArgueOverIsQuoted
{
    MPPortableDocument *document = [self read:
        @"%PMD-0.1\n%PMD:meta\nsubject: Di questo: e di quello\n"
        @"keyword: #tag\n%PMD:body\nciao\n%PMD:end\n"];
    NSString *markdown = MPMarkdownFromPortable(document);
    XCTAssertTrue([markdown containsString:
        @"subject: \"Di questo: e di quello\"\n"], @"%@", markdown);
    XCTAssertTrue([markdown containsString:@"keyword: \"#tag\"\n"]);
}

- (void)testNoMetadataMeansNoFrontMatter
{
    MPPortableDocument *document = [self read:
        @"%PMD-0.1\n%PMD:meta\n%PMD:body\nsolo testo\n%PMD:end\n"];
    XCTAssertEqualObjects(MPMarkdownFromPortable(document), @"solo testo\n");
}

- (void)testAPictureBecomesThePictureItself
{
    MPPortableDocument *document = [self read:[NSString stringWithFormat:
        @"%%PMD-0.1\n%%PMD:body\n![la rete](asset:rete)\n"
        @"%%PMD:asset rete image/png base64\n%@\n%%PMD:end\n", kMPPixel]];
    NSString *markdown = MPMarkdownFromPortable(document);
    XCTAssertTrue([markdown hasPrefix:@"![la rete](data:image/png;base64,"],
                  @"%@", markdown);
    XCTAssertTrue([markdown containsString:kMPPixel]);
    XCTAssertFalse([markdown containsString:@"asset:rete"]);
}

- (void)testAPictureThatIsNotThereStaysAsItIsWritten
{
    MPPortableDocument *document = [self read:
        @"%PMD-0.1\n%PMD:body\n![manca](asset:manca)\n%PMD:end\n"];
    XCTAssertEqualObjects(MPMarkdownFromPortable(document),
                          @"![manca](asset:manca)\n");
}

- (void)testAnAssetInsideCodeIsNotAPicture
{
    MPPortableDocument *document = [self read:[NSString stringWithFormat:
        @"%%PMD-0.1\n%%PMD:body\nSi scrive `asset:rete` così.\n\n"
        @"```\n![x](asset:rete)\n```\n"
        @"%%PMD:asset rete image/png base64\n%@\n%%PMD:end\n", kMPPixel]];
    NSString *markdown = MPMarkdownFromPortable(document);
    XCTAssertTrue([markdown containsString:@"`asset:rete`"], @"%@", markdown);
    XCTAssertTrue([markdown containsString:@"![x](asset:rete)"]);
    XCTAssertFalse([markdown containsString:@"data:image/png"]);
}

- (void)testWhatComesOutEndsWithALineEnding
{
    MPPortableDocument *document = [self read:
        @"%PMD-0.1\n%PMD:body\nsenza a capo in fondo\n%PMD:end\n"];
    XCTAssertTrue([MPMarkdownFromPortable(document) hasSuffix:@"\n"]);
}

@end


/** Writing one, which is the other half of being able to open one.
 *
 * A format the application reads and cannot write is a format a person
 * cannot work in; these are the questions about what comes out.
 */
@interface MPPortableWritingTests : XCTestCase
@property (strong) NSURL *folder;
@property (strong) NSURL *document;
@end

@implementation MPPortableWritingTests

- (void)setUp
{
    [super setUp];
    self.folder = [[NSURL fileURLWithPath:NSTemporaryDirectory()]
        URLByAppendingPathComponent:[NSUUID UUID].UUIDString];
    [[NSFileManager defaultManager] createDirectoryAtURL:self.folder
        withIntermediateDirectories:YES attributes:nil error:NULL];
    self.document = [self.folder URLByAppendingPathComponent:@"verbale.md"];
}

- (void)tearDown
{
    [[NSFileManager defaultManager] removeItemAtURL:self.folder error:NULL];
    [super tearDown];
}

- (NSString *)write:(NSString *)markdown
{
    MPPortableWriting *writing = MPWritePortableMarkdown(markdown,
                                                         self.document, nil);
    XCTAssertNotNil(writing.data);
    return [[NSString alloc] initWithData:writing.data
                                 encoding:NSUTF8StringEncoding];
}

- (NSURL *)writeFile:(NSString *)name ofData:(NSData *)data
{
    NSURL *file = [self.folder URLByAppendingPathComponent:name];
    [data writeToURL:file atomically:YES];
    return file;
}


#pragma mark - The shape of what comes out

- (void)testADocumentWithNothingSpecialInIt
{
    NSString *out = [self write:@"# Titolo\n\nDel testo.\n"];
    XCTAssertTrue([out hasPrefix:
        @"%PMD-0.1\n%PMD:meta\n%PMD:body\n# Titolo\n\nDel testo.\n"
        @"%PMD:style\n"], @"%@", [out substringToIndex:MIN(out.length, 200u)]);
    XCTAssertTrue([out hasSuffix:@"%PMD:end\n"]);
}

- (void)testADocumentWithNoStyleOfItsOwnCarriesTheOneTheFormatWrites
{
    // Without a face inside it a file does not lay out at all, so the
    // faces the format's own compiler embeds go in with the style that
    // names them.
    NSString *out = [self write:@"# Titolo\n"];
    XCTAssertTrue([out containsString:@"%PMD:style\n"], @"%@", out);
    XCTAssertTrue([out containsString:
        @"@font-face { font-family: \"Noto Serif\"; "
        @"src: url(asset:serif-regular); font-weight: 400; "
        @"font-style: normal; }"], @"%@", out);
    XCTAssertTrue([out containsString:
        @"body { font-family: \"Noto Serif\"; font-size: 10.5pt; "
        @"line-height: 1.45; }"], @"%@", out);
    XCTAssertTrue([out containsString:
        @"%PMD:asset serif-regular font/ttf base64\n"], @"%@", out);
    XCTAssertTrue([out containsString:
        @"%PMD:asset mono-regular font/ttf base64\n"], @"%@", out);
    // The licence of the faces travels with them.
    XCTAssertTrue([out containsString:@"SIL Open Font License"], @"%@", out);
}

- (void)testADocumentThatBringsItsOwnStyleIsLeftAlone
{
    MPPortableDocument *read = [self read:
        @"%PMD-0.1\n%PMD:body\nciao\n%PMD:style\npage { size: a4 }\n"
        @"%PMD:end\n"];
    MPPortableWriting *writing = MPWritePortableMarkdown(
        @"ciao\n", self.document, read.keepsakes);
    NSString *out = [[NSString alloc] initWithData:writing.data
                                          encoding:NSUTF8StringEncoding];
    XCTAssertTrue([out containsString:@"%PMD:style\npage { size: a4 }\n"],
                  @"%@", out);
    XCTAssertFalse([out containsString:@"@font-face"], @"%@", out);
}

- (void)testItAlwaysEndsWhereTheFormatSaysItDoes
{
    for (NSString *markdown in @[@"", @"senza a capo", @"con a capo\n"])
        XCTAssertTrue([[self write:markdown] hasSuffix:@"\n%PMD:end\n"],
                      @"%@", markdown);
}

- (void)testALineThatWouldReadAsAMarkerIsEscaped
{
    NSString *out = [self write:@"%PMD:end\n\\%PMD:end\nnormale\n"];
    XCTAssertTrue([out containsString:@"\\%PMD:end\n\\\\%PMD:end\nnormale\n"],
                  @"%@", out);
}


#pragma mark - The front matter

- (void)testFrontMatterBecomesMetadata
{
    NSString *out = [self write:
        @"---\ntitle: Verbale\nauthor:\n  - Ada\n  - Grace\n"
        @"date: 2026-12-29\n---\n\n# Verbale\n"];
    XCTAssertTrue([out hasPrefix:
        @"%PMD-0.1\n%PMD:meta\ntitle: Verbale\nauthor: Ada\n"
        @"author: Grace\ndate: 2026-12-29\n%PMD:body\n# Verbale\n"], @"%@",
        [out substringToIndex:MIN(out.length, 200u)]);
}

- (void)testAKeyIsWrittenTheWayTheFormatWantsIt
{
    NSString *out = [self write:@"---\nTitle: T\nmy_key: v\n---\n\nciao\n"];
    XCTAssertTrue([out containsString:@"title: T\n"], @"%@", out);
    XCTAssertTrue([out containsString:@"my-key: v\n"], @"%@", out);
}

- (void)testAQuotedValueLosesItsQuotes
{
    NSString *out = [self write:
        @"---\nsubject: \"Di questo: e di quello\"\n---\n\nciao\n"];
    XCTAssertTrue([out containsString:@"subject: Di questo: e di quello\n"],
                  @"%@", out);
}

- (void)testWhatCannotBeMetadataIsSaidRatherThanDropped
{
    MPPortableWriting *writing = MPWritePortableMarkdown(
        @"---\ntitle: T\nnested:\n  key: value\n---\n\nciao\n",
        self.document, nil);
    NSString *out = [[NSString alloc] initWithData:writing.data
                                          encoding:NSUTF8StringEncoding];
    XCTAssertTrue([out containsString:@"title: T\n"]);
    XCTAssertFalse([out containsString:@"nested"], @"%@", out);
    XCTAssertEqual(writing.metadataLeftOut.count, 1u);
    XCTAssertTrue([writing.metadataLeftOut[0] containsString:@"key: value"]);
}


#pragma mark - The pictures

- (void)testAPictureBesideTheDocumentIsWrittenInside
{
    NSData *bytes = [[NSData alloc] initWithBase64EncodedString:kMPPixel
                                                         options:0];
    [self writeFile:@"rete.png" ofData:bytes];
    NSString *out = [self write:@"![la rete](rete.png)\n"];
    XCTAssertTrue([out containsString:@"![la rete](asset:rete.png)\n"],
                  @"%@", out);
    XCTAssertTrue([out containsString:
        @"%PMD:asset rete.png image/png base64\n"], @"%@", out);
    // Wrapped at a width a text editor can live with, which is why the
    // line breaks come out before the comparison.
    NSString *flat = [out stringByReplacingOccurrencesOfString:@"\n"
                                                    withString:@""];
    XCTAssertTrue([flat containsString:kMPPixel], @"%@", out);
}

- (void)testADataURLBecomesAnAssetOfItsOwn
{
    NSString *out = [self write:[NSString stringWithFormat:
        @"![x](data:image/png;base64,%@)\n", kMPPixel]];
    XCTAssertTrue([out containsString:@"![x](asset:picture)\n"], @"%@", out);
    XCTAssertTrue([out containsString:
        @"%PMD:asset picture image/png base64\n"], @"%@", out);
    XCTAssertFalse([out containsString:@"data:image"], @"%@", out);
}

- (void)testTheSamePictureTwiceIsWrittenOnce
{
    NSData *bytes = [[NSData alloc] initWithBase64EncodedString:kMPPixel
                                                         options:0];
    [self writeFile:@"rete.png" ofData:bytes];
    NSString *out = [self write:@"![a](rete.png)\n\n![b](./rete.png)\n"];
    // The faces the document carries are assets too; of the picture there
    // is one.
    NSUInteger pictures = [out componentsSeparatedByString:
        @"image/png"].count - 1;
    XCTAssertEqual(pictures, 1u, @"%@", out);
    XCTAssertEqual([out componentsSeparatedByString:
        @"asset:rete.png"].count - 1, 2u);
}

- (void)testAPictureKeptOnTheWebStaysAnAddressAndIsSaid
{
    MPPortableWriting *writing = MPWritePortableMarkdown(
        @"![fuori](https://esempio.it/rete.png)\n", self.document, nil);
    NSString *out = [[NSString alloc] initWithData:writing.data
                                          encoding:NSUTF8StringEncoding];
    XCTAssertTrue([out containsString:@"https://esempio.it/rete.png"]);
    XCTAssertEqualObjects(writing.addressesKept,
                          @[@"https://esempio.it/rete.png"]);
}

- (void)testAPictureThatIsNotThereLeavesItsLinkAlone
{
    NSString *out = [self write:@"![manca](manca.png)\n"];
    XCTAssertTrue([out containsString:@"![manca](manca.png)\n"], @"%@", out);
    // Nothing was embedded for it: what is in there is the faces.
    XCTAssertFalse([out containsString:@"image/"], @"%@", out);
    XCTAssertFalse([out containsString:@"asset:manca"], @"%@", out);
}

- (void)testAnSVGIsWrittenAsTextAndNotAsBase64
{
    [self writeFile:@"schema.svg" ofData:
        [@"<svg><rect/></svg>\n" dataUsingEncoding:NSUTF8StringEncoding]];
    NSString *out = [self write:@"![s](schema.svg)\n"];
    XCTAssertTrue([out containsString:
        @"%PMD:asset schema.svg image/svg+xml utf8\n<svg><rect/></svg>\n"],
        @"%@", out);
}

- (void)testAnSVGHoldingAMarkerLineGoesInAsBase64
{
    // Written as text it would end its own section where that line sits.
    [self writeFile:@"finto.svg" ofData:
        [@"<svg>\n%PMD:end\n</svg>\n" dataUsingEncoding:NSUTF8StringEncoding]];
    NSString *out = [self write:@"![s](finto.svg)\n"];
    XCTAssertTrue([out containsString:
        @"%PMD:asset finto.svg image/svg+xml base64\n"], @"%@", out);
}


#pragma mark - What a file brought with it

- (MPPortableDocument *)read:(NSString *)text
{
    NSError *error = nil;
    MPPortableDocument *document = MPReadPortableMarkdown(
        [text dataUsingEncoding:NSUTF8StringEncoding], &error);
    XCTAssertNotNil(document, @"%@", error);
    return document;
}

- (void)testWhatTheApplicationDoesNotModelComesBackWordForWord
{
    MPPortableDocument *read = [self read:
        @"%PMD-0.1\n%PMD:meta\ntitle: T\n%PMD:body\nciao\n"
        @"%PMD:style\npage { size: a4 }\n"
        @"%PMD:form\nnome: Ada\n%PMD:end\n"];
    MPPortableWriting *writing = MPWritePortableMarkdown(
        MPMarkdownFromPortable(read), self.document, read.keepsakes);
    NSString *out = [[NSString alloc] initWithData:writing.data
                                          encoding:NSUTF8StringEncoding];
    XCTAssertTrue([out containsString:@"%PMD:style\npage { size: a4 }\n"],
                  @"%@", out);
    XCTAssertTrue([out containsString:@"%PMD:form\nnome: Ada\n"], @"%@", out);
    XCTAssertEqual(writing.sectionsDropped.count, 0u);
}

- (void)testALayoutGoesWhenTheTextItDescribesHasMoved
{
    MPPortableDocument *read = [self read:
        @"%PMD-0.1\n%PMD:body\nciao\n%PMD:layout\nversion 1\n"
        @"%PMD:signature ed25519\nxxx\n%PMD:end\n"];
    MPPortableWriting *writing = MPWritePortableMarkdown(
        @"ciao, e qualcosa in più\n", self.document, read.keepsakes);
    NSString *out = [[NSString alloc] initWithData:writing.data
                                          encoding:NSUTF8StringEncoding];
    XCTAssertFalse([out containsString:@"%PMD:layout"], @"%@", out);
    XCTAssertFalse([out containsString:@"%PMD:signature"], @"%@", out);
    XCTAssertEqualObjects(writing.sectionsDropped,
                          (@[@"layout", @"signature"]));
}

- (void)testAndStaysWhenTheTextIsTheSame
{
    MPPortableDocument *read = [self read:
        @"%PMD-0.1\n%PMD:body\nciao\n%PMD:layout\nversion 1\n%PMD:end\n"];
    MPPortableWriting *writing = MPWritePortableMarkdown(
        MPMarkdownFromPortable(read), self.document, read.keepsakes);
    NSString *out = [[NSString alloc] initWithData:writing.data
                                          encoding:NSUTF8StringEncoding];
    XCTAssertTrue([out containsString:@"%PMD:layout\nversion 1\n"],
                  @"%@", out);
    XCTAssertEqual(writing.sectionsDropped.count, 0u);
}

- (void)testTheVersionOfTheFileItCameFromIsKept
{
    MPPortableDocument *read = [self read:
        @"%PMD-0.9\n%PMD:body\nciao\n%PMD:end\n"];
    MPPortableWriting *writing = MPWritePortableMarkdown(
        MPMarkdownFromPortable(read), self.document, read.keepsakes);
    XCTAssertTrue([[[NSString alloc] initWithData:writing.data
        encoding:NSUTF8StringEncoding] hasPrefix:@"%PMD-0.9\n"]);
}


#pragma mark - There and back

- (void)testWritingWhatWasReadGivesTheSameFileAgain
{
    // The picture written the way this application writes one: base64
    // wrapped at a width a text editor can live with, which the format
    // allows because it ignores the line breaks.
    NSString *wrapped = [NSString stringWithFormat:@"%@\n%@",
        [kMPPixel substringToIndex:76], [kMPPixel substringFromIndex:76]];
    NSString *original = [NSString stringWithFormat:
        @"%%PMD-0.1\n%%PMD:meta\ntitle: Verbale\nauthor: Ada\n"
        @"author: Grace\n%%PMD:body\n# Verbale\n\n![la rete](asset:rete)\n"
        @"\n\\%%PMD:end è una riga, non un marcatore\n"
        @"%%PMD:style\npage { size: a4 }\n"
        @"%%PMD:asset rete image/png base64\n%@\n%%PMD:end\n", wrapped];
    MPPortableDocument *read = [self read:original];
    MPPortableWriting *writing = MPWritePortableMarkdown(
        MPMarkdownFromPortable(read), self.document, read.keepsakes);
    NSString *out = [[NSString alloc] initWithData:writing.data
                                          encoding:NSUTF8StringEncoding];
    XCTAssertEqualObjects(out, original);
}

- (void)testWritingTwiceWritesTheSameThing
{
    NSData *bytes = [[NSData alloc] initWithBase64EncodedString:kMPPixel
                                                         options:0];
    [self writeFile:@"rete.png" ofData:bytes];
    NSString *markdown = @"---\ntitle: T\n---\n\n# T\n\n![r](rete.png)\n";

    MPPortableWriting *first = MPWritePortableMarkdown(markdown,
                                                       self.document, nil);
    MPPortableDocument *read = MPReadPortableMarkdown(first.data, NULL);
    XCTAssertNotNil(read);
    MPPortableWriting *second = MPWritePortableMarkdown(
        MPMarkdownFromPortable(read), self.document, read.keepsakes);
    XCTAssertEqualObjects(second.data, first.data);
}

@end


/** Opening one, which is the thing a person actually does.
 *
 * The questions above are about strings; these are about a file on disk
 * going through the document controller, because that is where a type
 * nobody declared, or a reader nobody called, would show up.
 */
@interface MPPortableMarkdownOpeningTests : XCTestCase
@property (strong) NSURL *folder;
@property (strong) MPDocument *document;
@end

@implementation MPPortableMarkdownOpeningTests

- (void)setUp
{
    [super setUp];
    self.folder = [[NSURL fileURLWithPath:NSTemporaryDirectory()]
        URLByAppendingPathComponent:[NSUUID UUID].UUIDString];
    [[NSFileManager defaultManager] createDirectoryAtURL:self.folder
        withIntermediateDirectories:YES attributes:nil error:NULL];
}

- (void)tearDown
{
    [self.document close];
    self.document = nil;
    [[NSFileManager defaultManager] removeItemAtURL:self.folder error:NULL];
    [super tearDown];
}

/// Whether the menu would offer that command on that document.
- (BOOL)offers:(SEL)action on:(MPDocument *)document
{
    NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:@"" action:action
                                           keyEquivalent:@""];
    return [document validateUserInterfaceItem:item];
}

/// Opens that text as a file with that name, and waits for the document.
- (MPDocument *)open:(NSString *)text named:(NSString *)name
{
    NSURL *file = [self.folder URLByAppendingPathComponent:name];
    XCTAssertTrue([text writeToURL:file atomically:YES
                          encoding:NSUTF8StringEncoding error:NULL]);

    XCTestExpectation *opened = [self expectationWithDescription:@"opened"];
    __block MPDocument *document = nil;
    // Displayed: the text lives in the editor, and without a window there
    // is no editor to hold it.
    [[NSDocumentController sharedDocumentController]
        openDocumentWithContentsOfURL:file display:YES
                    completionHandler:^(NSDocument *made, BOOL wasOpen,
                                        NSError *error) {
        XCTAssertNotNil(made, @"%@", error);
        document = (MPDocument *)made;
        [opened fulfill];
    }];
    [self waitForExpectationsWithTimeout:10.0 handler:nil];
    self.document = document;

    // The window fills its editor on the main queue once it is on screen,
    // so the text arrives a turn of the run loop after the document does.
    NSDate *until = [NSDate dateWithTimeIntervalSinceNow:5.0];
    while (!document.markdown.length && [until timeIntervalSinceNow] > 0.0)
    {
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode
                                 beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
    }
    return document;
}

- (void)testOpeningOneGivesTheDocumentItHolds
{
    MPDocument *document = [self open:[NSString stringWithFormat:
        @"%%PMD-0.1\n%%PMD:meta\ntitle: Verbale\nauthor: Ada\n"
        @"author: Grace\n%%PMD:body\n# Verbale\n\n![x](asset:pixel)\n"
        @"%%PMD:asset pixel image/png base64\n%@\n%%PMD:end\n", kMPPixel]
                                named:@"verbale.pmd"];
    NSString *markdown = document.markdown;
    XCTAssertTrue([markdown hasPrefix:@"---\ntitle: Verbale\n"], @"%@",
                  markdown);
    XCTAssertTrue([markdown containsString:@"author:\n  - Ada\n  - Grace\n"]);
    XCTAssertTrue([markdown containsString:@"# Verbale"]);
    XCTAssertTrue([markdown containsString:@"](data:image/png;base64,"]);
    XCTAssertFalse([markdown containsString:@"%PMD:"], @"%@", markdown);
}

- (void)testOpeningOneOpensItInThatFormat
{
    MPDocument *document = [self open:
        @"%PMD-0.1\n%PMD:body\nciao\n%PMD:end\n" named:@"formato.pmd"];
    // Not locked any more: the format is written as well as read, and the
    // document says which of the two it is written in.
    XCTAssertFalse(document.readOnly);
    XCTAssertTrue(document.writesPortableMarkdown);
}

- (void)testTheFirstLineDecidesAndNotTheName
{
    // The same bytes under a name that says nothing: still read as PMD.
    MPDocument *document = [self open:
        @"%PMD-0.1\n%PMD:meta\ntitle: T\n%PMD:body\nciao\n%PMD:end\n"
                                named:@"senza-estensione"];
    XCTAssertEqualObjects(document.markdown, @"---\ntitle: T\n---\n\nciao\n");
}

- (void)testAnOrdinaryDocumentIsWrittenAsMarkdown
{
    MPDocument *document = [self open:@"# Solo Markdown\n"
                                named:@"normale.md"];
    XCTAssertFalse(document.readOnly);
    XCTAssertFalse(document.writesPortableMarkdown);
    XCTAssertEqualObjects(document.markdown, @"# Solo Markdown\n");
}

- (void)testAFileCalledPmdThatIsNotOneOpensAsTextAndStaysText
{
    MPDocument *document = [self open:@"# Solo Markdown, con un altro nome\n"
                                named:@"bugiardo.pmd"];
    // Still their file on screen, and no longer a document that would
    // write Portable Markdown over it.
    XCTAssertEqualObjects(document.markdown,
                          @"# Solo Markdown, con un altro nome\n");
    XCTAssertFalse(document.writesPortableMarkdown);

    NSURL *again = [self.folder URLByAppendingPathComponent:@"ancora.pmd"];
    XCTAssertTrue([document writeToURL:again ofType:document.fileType
                                 error:NULL]);
    XCTAssertEqualObjects([NSString stringWithContentsOfURL:again
        encoding:NSUTF8StringEncoding error:NULL],
        @"# Solo Markdown, con un altro nome\n");
}

- (void)testOneThatOpensLikeOneAndIsBrokenAlsoOpensAsText
{
    // The header is there and the body is not: the reader cannot make a
    // document of it, and refusing to open would leave nothing on screen.
    MPDocument *document = [self open:@"%PMD-0.1\n%PMD:meta\ntitle: T\n"
                                       @"%PMD:end\n" named:@"rotto.pmd"];
    XCTAssertTrue([document.markdown hasPrefix:@"%PMD-0.1\n"]);
    XCTAssertFalse(document.writesPortableMarkdown);
}

- (void)testAFileWithAByteOrderMarkStillOpensAsOne
{
    NSURL *file = [self.folder URLByAppendingPathComponent:@"bom.pmd"];
    NSMutableData *data = [NSMutableData dataWithBytes:"\xEF\xBB\xBF"
                                                length:3];
    [data appendData:[@"%PMD-0.1\n%PMD:meta\ntitle: T\n%PMD:body\nciao\n"
                       @"%PMD:end\n" dataUsingEncoding:NSUTF8StringEncoding]];
    XCTAssertTrue([data writeToURL:file atomically:YES]);

    XCTestExpectation *opened = [self expectationWithDescription:@"opened"];
    __block MPDocument *document = nil;
    [[NSDocumentController sharedDocumentController]
        openDocumentWithContentsOfURL:file display:YES
                    completionHandler:^(NSDocument *made, BOOL wasOpen,
                                        NSError *error) {
        document = (MPDocument *)made;
        [opened fulfill];
    }];
    [self waitForExpectationsWithTimeout:10.0 handler:nil];
    self.document = document;
    NSDate *until = [NSDate dateWithTimeIntervalSinceNow:5.0];
    while (!document.markdown.length && [until timeIntervalSinceNow] > 0.0)
    {
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode
                                 beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
    }
    XCTAssertTrue(document.writesPortableMarkdown);
    XCTAssertEqualObjects(document.markdown, @"---\ntitle: T\n---\n\nciao\n");
}

- (void)testTheFileOnDiskIsComparedWithWhatItWouldSay
{
    // The file holds sections and base64; the editor holds the document
    // they make. Compared as they stand, every .pmd would look changed the
    // moment it was saved, and the watcher would reload it — or ask about
    // it — every time.
    NSString *file = @"%PMD-0.1\n%PMD:meta\ntitle: T\n%PMD:body\nciao\n"
        @"%PMD:end\n";
    MPDocument *portable = [self open:file named:@"confronto.pmd"];
    XCTAssertEqualObjects([portable textAsShownFor:file], portable.markdown);
    [portable close];
    self.document = nil;

    // A Markdown document compares with itself, as it always did.
    MPDocument *markdown = [self open:@"# Testo\n" named:@"testo.md"];
    XCTAssertEqualObjects([markdown textAsShownFor:@"# Altro\n"],
                          @"# Altro\n");
}

- (void)testSavingOneBackKeepsWhatTheFileBroughtWithIt
{
    NSString *original = [NSString stringWithFormat:
        @"%%PMD-0.1\n%%PMD:meta\ntitle: Verbale\n%%PMD:body\n# Verbale\n"
        @"\n![r](asset:rete)\n%%PMD:style\npage { size: a4 }\n"
        @"%%PMD:asset rete image/png base64\n%@\n%%PMD:end\n", kMPPixel];
    MPDocument *document = [self open:original named:@"verbale.pmd"];
    XCTAssertTrue(document.writesPortableMarkdown);

    NSURL *again = [self.folder URLByAppendingPathComponent:@"di-nuovo.pmd"];
    NSError *error = nil;
    XCTAssertTrue([document writeToURL:again ofType:document.fileType
                                 error:&error], @"%@", error);

    NSString *written = [NSString stringWithContentsOfURL:again
        encoding:NSUTF8StringEncoding error:NULL];
    XCTAssertTrue([written hasPrefix:@"%PMD-0.1\n"], @"%@", written);
    XCTAssertTrue([written containsString:@"title: Verbale\n"]);
    // The picture went back in, under the name the file gave it, and the
    // style this application has no opinion about came back word for word.
    XCTAssertTrue([written containsString:@"![r](asset:rete)"], @"%@", written);
    XCTAssertTrue([written containsString:
        @"%PMD:asset rete image/png base64\n"]);
    XCTAssertTrue([written containsString:@"%PMD:style\npage { size: a4 }\n"]);
    XCTAssertFalse([written containsString:@"data:image"]);
}

- (void)testAMarkdownDocumentIsWrittenAsMarkdown
{
    MPDocument *document = [self open:@"# Testo\n" named:@"testo.md"];
    NSURL *again = [self.folder URLByAppendingPathComponent:@"ancora.md"];
    XCTAssertTrue([document writeToURL:again ofType:document.fileType
                                 error:NULL]);
    XCTAssertEqualObjects([NSString stringWithContentsOfURL:again
        encoding:NSUTF8StringEncoding error:NULL], @"# Testo\n");
}

- (void)testEachDocumentIsOfferedTheOtherFormat
{
    MPDocument *markdown = [self open:@"# Testo\n" named:@"uno.md"];
    XCTAssertTrue([self offers:@selector(writeAsPortableMarkdown:)
                            on:markdown]);
    XCTAssertFalse([self offers:@selector(writeAsMarkdown:) on:markdown]);
    [markdown close];

    MPDocument *portable = [self open:@"%PMD-0.1\n%PMD:body\nx\n%PMD:end\n"
                                named:@"due.pmd"];
    XCTAssertFalse([self offers:@selector(writeAsPortableMarkdown:)
                             on:portable]);
    XCTAssertTrue([self offers:@selector(writeAsMarkdown:) on:portable]);
}

/// An untitled document of that type, with its editor loaded and ready.
- (MPDocument *)untitledOfType:(NSString *)type
{
    NSError *error = nil;
    NSDocumentController *controller =
        [NSDocumentController sharedDocumentController];
    MPDocument *document =
        (MPDocument *)[controller makeUntitledDocumentOfType:type
                                                       error:&error];
    XCTAssertNotNil(document, @"%@", error);
    [controller addDocument:document];
    [document makeWindowControllers];
    [document showWindows];
    self.document = document;

    NSDate *until = [NSDate dateWithTimeIntervalSinceNow:5.0];
    while (!document.editor && [until timeIntervalSinceNow] > 0.0)
    {
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode
            beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
    }
    XCTAssertNotNil(document.editor);
    return document;
}

/// Waits for the reading that follows a paste, which happens a turn of the
/// run loop later so that the paste is an undo of its own.
- (void)waitForTheReading:(MPDocument *)document
{
    NSDate *until = [NSDate dateWithTimeIntervalSinceNow:5.0];
    while ([document.editor.string containsString:@"%PMD:"]
           && [until timeIntervalSinceNow] > 0.0)
    {
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode
            beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
    }
}

/// A whole Portable Markdown document, as somebody would copy one.
- (NSString *)pastedSource
{
    return [NSString stringWithFormat:
        @"%%PMD-0.1\n%%PMD:meta\ntitle: Incollato\n%%PMD:body\n"
        @"# Incollato\n\n![p](asset:pixel)\n%%PMD:style\n"
        @"page { size: a4 }\n%%PMD:asset pixel image/png base64\n%@\n"
        @"%%PMD:end\n", kMPPixel];
}

- (void)testPastingAWholeDocumentReadsItTheWayOpeningOneWould
{
    MPDocument *document = [self untitledOfType:@"net.daringfireball.markdown"];
    [document.editor insertText:[self pastedSource]
               replacementRange:NSMakeRange(0, 0)];
    [self waitForTheReading:document];

    NSString *shown = document.editor.string;
    XCTAssertTrue([shown hasPrefix:@"---\ntitle: Incollato\n"], @"%@", shown);
    XCTAssertTrue([shown containsString:@"# Incollato"]);
    XCTAssertTrue([shown containsString:@"](data:image/png;base64,"]);
    XCTAssertFalse([shown containsString:@"%PMD:"], @"%@", shown);
}

- (void)testADocumentPastedIntoAnEmptyOneIsWrittenInItsOwnFormat
{
    MPDocument *document = [self untitledOfType:@"net.daringfireball.markdown"];
    XCTAssertFalse(document.writesPortableMarkdown);
    [document.editor insertText:[self pastedSource]
               replacementRange:NSMakeRange(0, 0)];
    [self waitForTheReading:document];

    XCTAssertTrue(document.writesPortableMarkdown);
    NSString *written = [[NSString alloc]
        initWithData:[document dataOfType:document.fileType error:NULL]
            encoding:NSUTF8StringEncoding];
    XCTAssertTrue([written hasPrefix:@"%PMD-0.1\n"], @"%@", written);
    XCTAssertTrue([written containsString:@"title: Incollato\n"]);
    // What the editor has no place for came in with the paste and stayed.
    XCTAssertTrue([written containsString:@"%PMD:style\npage { size: a4 }\n"],
                  @"%@", written);
    XCTAssertTrue([written containsString:@"![p](asset:pixel)"], @"%@", written);
    XCTAssertFalse([written containsString:@"data:image"], @"%@", written);
}

- (void)testPastingOneIntoADocumentWithTextInItLeavesTheFormatAlone
{
    MPDocument *document = [self untitledOfType:@"net.daringfireball.markdown"];
    document.editor.string = @"Quello che stavo scrivendo.\n";
    [document.editor insertText:[self pastedSource]
               replacementRange:NSMakeRange(document.editor.string.length, 0)];
    [self waitForTheReading:document];

    NSString *shown = document.editor.string;
    XCTAssertTrue([shown hasPrefix:@"Quello che stavo scrivendo.\n"], @"%@",
                  shown);
    XCTAssertTrue([shown containsString:@"# Incollato"], @"%@", shown);
    XCTAssertFalse([shown containsString:@"%PMD:"], @"%@", shown);
    // A document pasted into a document is text, and this one is Markdown.
    XCTAssertFalse(document.writesPortableMarkdown);
}

- (void)testHalfADocumentOnThePasteboardIsLeftAsItIs
{
    MPDocument *document = [self untitledOfType:@"net.daringfireball.markdown"];
    // No body section: this is a piece of one, quoted in an explanation.
    NSString *piece = @"%PMD-0.1\n%PMD:meta\ntitle: Solo un pezzo\n";
    [document.editor insertText:piece replacementRange:NSMakeRange(0, 0)];
    [[NSRunLoop currentRunLoop] runUntilDate:
        [NSDate dateWithTimeIntervalSinceNow:0.3]];
    XCTAssertEqualObjects(document.editor.string, piece);
    XCTAssertFalse(document.writesPortableMarkdown);
}

- (void)testUndoingTheReadingGivesTheSourceBack
{
    MPDocument *document = [self untitledOfType:@"net.daringfireball.markdown"];
    [document.editor insertText:[self pastedSource]
               replacementRange:NSMakeRange(0, 0)];
    [self waitForTheReading:document];
    XCTAssertFalse([document.editor.string containsString:@"%PMD:"]);

    [document.editor.undoManager undo];
    [[NSRunLoop currentRunLoop] runUntilDate:
        [NSDate dateWithTimeIntervalSinceNow:0.3]];
    // Back to what was on the pasteboard, and it stays back: reading it
    // again here would make the undo a command that does nothing.
    XCTAssertEqualObjects(document.editor.string, [self pastedSource]);
}

- (void)testTextThatAlreadyIsOneIsWrittenAndNotWrappedAgain
{
    MPDocument *document =
        [self untitledOfType:@"com.portablemarkdown.pmd"];
    // Set, not pasted: typed out by hand, or put back by an undo.
    document.editor.string = [self pastedSource];
    NSString *written = [[NSString alloc]
        initWithData:[document dataOfType:document.fileType error:NULL]
            encoding:NSUTF8StringEncoding];
    XCTAssertEqualObjects(written, [self pastedSource]);
    XCTAssertFalse([written containsString:@"\\%PMD:"], @"%@", written);
}

/// Asks the preview a question, and waits for its answer.
- (id)askThePreview:(NSString *)script of:(MPDocument *)document
{
    __block id answer = nil;
    __block BOOL done = NO;
    [document.preview evaluateJavaScript:script
                       completionHandler:^(id result, NSError *error) {
        answer = result;
        done = YES;
    }];
    NSDate *until = [NSDate dateWithTimeIntervalSinceNow:5.0];
    while (!done && [until timeIntervalSinceNow] > 0.0)
    {
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode
            beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.02]];
    }
    return answer;
}

- (void)testItIsShownAsThePagesTheFormatGivesIt
{
    // A document written the way this application writes one: the style
    // and the faces are in it, so it has pages to be shown as.
    MPPortableWriting *writing = MPWritePortableMarkdown(
        @"# Titolo\n\nDel testo, abbastanza perché una pagina ci sia.\n",
        nil, nil);
    NSString *text = [[NSString alloc] initWithData:writing.data
                                           encoding:NSUTF8StringEncoding];
    MPDocument *document = [self open:text named:@"pagine.pmd"];
    XCTAssertTrue(document.writesPortableMarkdown);
    XCTAssertNotNil(document.preview);

    // The pages are drawn by the reference implementation, which the page
    // loads as a WebAssembly module: it takes a turn or two of the run
    // loop to compile it and answer.
    NSNumber *pages = nil;
    NSDate *until = [NSDate dateWithTimeIntervalSinceNow:30.0];
    while ([until timeIntervalSinceNow] > 0.0)
    {
        pages = [self askThePreview:
            @"document.querySelectorAll('.pmd-page').length" of:document];
        if (pages.integerValue > 0)
            break;
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode
            beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.2]];
    }
    NSString *problems = [self askThePreview:
        @"document.getElementById('pmd-problems').textContent" of:document];
    XCTAssertEqualObjects(problems, @"", @"%@", problems);
    XCTAssertEqual(pages.integerValue, 1, @"pagine: %@", pages);

    // And it is a picture of a page, not this application's markup.
    NSString *source = [self askThePreview:
        @"document.querySelector('.pmd-page').src.slice(0, 30)" of:document];
    XCTAssertTrue([source hasPrefix:@"data:image/svg+xml"], @"%@", source);
}

- (void)testTypingInItRedrawsThePagesRatherThanTheWholeViewer
{
    MPPortableWriting *writing = MPWritePortableMarkdown(@"# Titolo\n",
                                                         nil, nil);
    NSString *text = [[NSString alloc] initWithData:writing.data
                                           encoding:NSUTF8StringEncoding];
    MPDocument *document = [self open:text named:@"ridisegna.pmd"];

    NSString *(^drawing)(void) = ^NSString *{
        return [self askThePreview:
            @"(document.querySelector('.pmd-page') || {}).src || ''"
                                of:document];
    };
    NSDate *until = [NSDate dateWithTimeIntervalSinceNow:30.0];
    while (!drawing().length && [until timeIntervalSinceNow] > 0.0)
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode
            beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.2]];
    NSString *before = drawing();
    XCTAssertTrue(before.length > 0);

    // What is in the editor is the document: change it and the page is
    // drawn again, in the viewer that is already up.
    document.editor.string = [document.editor.string
        stringByAppendingString:@"\n\nUna riga in più.\n"];
    [document showPortablePages];

    until = [NSDate dateWithTimeIntervalSinceNow:30.0];
    while ([drawing() isEqualToString:before]
           && [until timeIntervalSinceNow] > 0.0)
    {
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode
            beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.2]];
    }
    XCTAssertNotEqualObjects(drawing(), before);
}

/// Waits until that word is on a page, and says how many words are.
///
/// Waiting for "a word, any word" is waiting for the wrong thing: the
/// first drawing of a document can be an earlier state of it — a title
/// and a page number — and a test that went ahead at that moment would
/// look for a word that is two keystrokes away from existing.
- (NSNumber *)waitFor:(NSString *)word of:(MPDocument *)document
{
    NSString *script = [NSString stringWithFormat:
        @"(function(){var all=[].slice.call("
        @"document.querySelectorAll('.pmd-layer span'));"
        @"return all.filter(function(e){return e.textContent==='%@';})"
        @".length ? all.length : 0;})()", word];

    NSNumber *words = nil;
    NSDate *until = [NSDate dateWithTimeIntervalSinceNow:60.0];
    while ([until timeIntervalSinceNow] > 0.0)
    {
        words = [self askThePreview:script of:document];
        if (words.integerValue > 0)
            break;
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode
            beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.2]];
    }
    // Said here rather than left to whatever the test goes on to check:
    // a page that never drew is one failure, not three strange ones.
    XCTAssertGreaterThan(words.integerValue, 0,
                         @"«%@» non è finita su nessuna pagina", word);
    return words;
}

/// A document with enough on its page that a word can be pointed at.
- (MPDocument *)pagesNamed:(NSString *)name
{
    MPPortableWriting *writing = MPWritePortableMarkdown(
        @"# Titolo\n\nDel testo, abbastanza perché una pagina ci sia.\n",
        nil, nil);
    NSString *text = [[NSString alloc] initWithData:writing.data
                                           encoding:NSUTF8StringEncoding];
    return [self open:text named:name];
}

- (void)testTheWordsOnAPageAreTextThatCanBeSelectedAndCopied
{
    MPDocument *document = [self pagesNamed:@"parole.pmd"];
    NSNumber *words = [self waitFor:@"abbastanza" of:document];
    NSString *dump = [self askThePreview:
        @"JSON.stringify({p:document.querySelectorAll('.pmd-page').length,"
        @"t:[].slice.call(document.querySelectorAll('.pmd-layer span'))"
        @".map(function(e){return e.textContent;}),"
        @"problems:document.getElementById('pmd-problems').textContent})"
                                      of:document];
    XCTAssertGreaterThan(words.integerValue, 5, @"parole: %@ — %@",
                         words, dump);

    // Picked out of the page, the words come with the spaces between
    // them: a page that copies as "Deltesto,abbastanza" is a page nobody
    // can quote from.
    NSString *copied = [self askThePreview:
        @"(function(){var s=[].slice.call("
        @"document.querySelectorAll('.pmd-layer span'));"
        @"var a=s.filter(function(e){return e.textContent==='Del';})[0];"
        @"var b=s.filter(function(e){"
        @"return e.textContent==='abbastanza';})[0];"
        @"var r=document.createRange();r.setStart(a.firstChild,0);"
        @"r.setEnd(b.firstChild,b.textContent.length);"
        @"var sel=getSelection();sel.removeAllRanges();sel.addRange(r);"
        @"return sel.toString();})()" of:document];
    XCTAssertEqualObjects(copied, @"Del testo, abbastanza", @"%@", copied);

    // And none of it can be seen: what is read is the page underneath.
    NSString *colour = [self askThePreview:
        @"getComputedStyle(document.querySelector('.pmd-layer span')).color"
                                        of:document];
    XCTAssertEqualObjects(colour, @"rgba(0, 0, 0, 0)", @"%@", colour);
}

- (void)testAnAskToDrawThatArrivesMidReadingIsAnsweredAndNotDropped
{
    MPDocument *document = [self pagesNamed:@"corsa.pmd"];
    [self waitFor:@"abbastanza" of:document];

    NSInteger before =
        [[self askThePreview:@"window.pmdDrawn" of:document] integerValue];
    XCTAssertGreaterThan(before, 0);

    // Two asks in the same turn: the second one cannot help but arrive
    // while the first is still reading the file. Somebody writing sends
    // exactly this, a keystroke at a time, and a viewer that drops what
    // arrives mid-reading stops at whatever it happened to catch — the
    // document then goes quiet and nothing ever asks again.
    [self askThePreview:@"window.pmdRefresh(); window.pmdRefresh(); 1"
                     of:document];

    NSInteger after = before;
    NSDate *until = [NSDate dateWithTimeIntervalSinceNow:20.0];
    while (after < before + 2 && [until timeIntervalSinceNow] > 0.0)
    {
        after = [[self askThePreview:@"window.pmdDrawn" of:document]
                    integerValue];
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode
            beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
    }
    XCTAssertGreaterThanOrEqual(after, before + 2,
                                @"disegni: %ld → %ld", (long)before,
                                (long)after);
}

- (void)testClickingAWordOnAPagePutsTheCaretOnItInTheEditor
{
    MPDocument *document = [self pagesNamed:@"clic.pmd"];
    [self waitFor:@"abbastanza" of:document];

    NSRange word = [document.editor.string rangeOfString:@"abbastanza"];
    XCTAssertNotEqual(word.location, (NSUInteger)NSNotFound);
    document.editor.selectedRange = NSMakeRange(0, 0);

    [self askThePreview:
        @"(function(){var s=[].slice.call("
        @"document.querySelectorAll('.pmd-layer span'));"
        @"var w=s.filter(function(e){"
        @"return e.textContent==='abbastanza';})[0];"
        @"var b=w.getBoundingClientRect();"
        @"w.dispatchEvent(new MouseEvent('click',{bubbles:true,"
        @"clientX:b.left+1,clientY:b.top+b.height/2}));return 1;})()"
                     of:document];

    NSDate *until = [NSDate dateWithTimeIntervalSinceNow:10.0];
    while (document.editor.selectedRange.location != word.location
           && [until timeIntervalSinceNow] > 0.0)
    {
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode
            beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
    }
    XCTAssertEqual(document.editor.selectedRange.location, word.location,
                   @"la parola è a %lu", (unsigned long)word.location);
}

- (void)testTheCaretInTheEditorMarksTheWordOnThePage
{
    MPDocument *document = [self pagesNamed:@"segno.pmd"];
    [self waitFor:@"abbastanza" of:document];

    NSRange word = [document.editor.string rangeOfString:@"abbastanza"];
    XCTAssertGreaterThan(document.portableWords.count, (NSUInteger)3,
                         @"parole note: %@", document.portableWords);
    document.editor.selectedRange = NSMakeRange(word.location + 2, 0);

    NSString *marked = nil;
    NSDate *until = [NSDate dateWithTimeIntervalSinceNow:10.0];
    while (![marked isEqualToString:@"abbastanza"]
           && [until timeIntervalSinceNow] > 0.0)
    {
        marked = [self askThePreview:
            @"(document.querySelector('.pmd-here')||{}).textContent||''"
                                  of:document];
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode
            beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.1]];
    }
    XCTAssertEqualObjects(marked, @"abbastanza");
}

/// A document of several pages, so that there is somewhere to scroll to.
- (MPDocument *)manyPagesNamed:(NSString *)name
{
    NSMutableString *body = [NSMutableString stringWithString:@"# Titolo\n\n"];
    for (NSUInteger i = 0; i < 120; i++)
        [body appendFormat:@"Paragrafo numero %lu, scritto con abbastanza "
                           @"parole perché la pagina si riempia e ne "
                           @"cominci un'altra dopo di essa.\n\n",
                           (unsigned long)i];
    // No full stop after it: a page draws "ultima." as one word, and a
    // test that waited for "ultima" would wait for ever.
    [body appendString:@"E questa riga ultima chiude il documento.\n"];

    MPPortableWriting *writing = MPWritePortableMarkdown(body, nil, nil);
    NSString *text = [[NSString alloc] initWithData:writing.data
                                           encoding:NSUTF8StringEncoding];
    return [self open:text named:name];
}

- (void)testTheEditorMovingDoesNotSendThePagesBackToTheFirstOne
{
    // The pages carry no blocks with source offsets in them, and the
    // script that keeps the Markdown preview in step answers a page it
    // finds none in by going to the top. So every click on a word, every
    // arrow key and every pause in the writing threw the reader back to
    // page one — the pages were in step with nothing at all.
    MPDocument *document = [self manyPagesNamed:@"scorri.pmd"];
    [self waitFor:@"ultima" of:document];

    NSUInteger end = document.editor.string.length;
    XCTAssertGreaterThan(end, (NSUInteger)2000);
    NSRange last = NSMakeRange(end - 1, 0);
    document.editor.selectedRange = last;
    [document.editor scrollRangeToVisible:last];

    NSDate *until = [NSDate dateWithTimeIntervalSinceNow:5.0];
    NSClipView *clip = document.editor.enclosingScrollView.contentView;
    while (NSMinY(clip.bounds) <= 0.0 && [until timeIntervalSinceNow] > 0.0)
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode
            beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
    XCTAssertGreaterThan(NSMinY(clip.bounds), 0.0,
                         @"l'editor non ha scorso: non c'è niente da provare");

    XCTAssertTrue([document scrollPreviewToEditorTop]);

    double top = 0.0;
    until = [NSDate dateWithTimeIntervalSinceNow:10.0];
    while (top <= 0.0 && [until timeIntervalSinceNow] > 0.0)
    {
        top = [[self askThePreview:@"window.scrollY" of:document]
                  doubleValue];
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode
            beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
    }
    XCTAssertGreaterThan(top, 0.0, @"le pagine sono tornate alla prima");
}

- (void)testClickingAWordOnALaterPageLeavesThePagesWhereTheyAre
{
    // The whole gesture, as somebody reading page four does it: scroll
    // down, click a word to correct it. The caret goes to that word and
    // the pages stay on the page that was clicked — which is the one
    // thing they were not doing.
    MPDocument *document = [self manyPagesNamed:@"clic-lontano.pmd"];
    [self waitFor:@"ultima" of:document];

    [self askThePreview:
        @"window.scrollTo(0, document.documentElement.scrollHeight); 1"
                     of:document];
    double down = [[self askThePreview:@"window.scrollY" of:document]
                      doubleValue];
    XCTAssertGreaterThan(down, 0.0, @"non c'è nessuna pagina più in là");

    NSRange word = [document.editor.string rangeOfString:@"ultima"];
    XCTAssertNotEqual(word.location, (NSUInteger)NSNotFound);
    document.editor.selectedRange = NSMakeRange(0, 0);

    [self askThePreview:
        @"(function(){var s=[].slice.call("
        @"document.querySelectorAll('.pmd-layer span'));"
        @"var w=s.filter(function(e){"
        @"return e.textContent==='ultima';})[0];"
        @"var b=w.getBoundingClientRect();"
        @"w.dispatchEvent(new MouseEvent('click',{bubbles:true,"
        @"clientX:b.left+1,clientY:b.top+b.height/2}));return 1;})()"
                     of:document];

    NSDate *until = [NSDate dateWithTimeIntervalSinceNow:10.0];
    while (document.editor.selectedRange.location != word.location
           && [until timeIntervalSinceNow] > 0.0)
    {
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode
            beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
    }
    XCTAssertEqual(document.editor.selectedRange.location, word.location);

    // Whatever the panes say to each other after that, the pages are not
    // back at the beginning.
    until = [NSDate dateWithTimeIntervalSinceNow:2.0];
    while ([until timeIntervalSinceNow] > 0.0)
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode
            beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.1]];
    double after = [[self askThePreview:@"window.scrollY" of:document]
                       doubleValue];
    XCTAssertGreaterThan(after, 0.0, @"le pagine sono tornate alla prima");
}

- (void)testThePagesGoToTheWordTheEditorIsShowing
{
    MPDocument *document = [self manyPagesNamed:@"insieme.pmd"];
    [self waitFor:@"ultima" of:document];

    // Asked for one word in particular, the pages put that word at the
    // top of the view rather than somewhere in the middle of it.
    NSString *where = [self askThePreview:
        @"(function(){var s=[].slice.call("
        @"document.querySelectorAll('.pmd-layer span'));"
        @"var i=Math.floor(s.length*0.8);"
        @"window.pmdScrollTo(i);"
        @"var b=s[i].getBoundingClientRect();"
        @"return JSON.stringify({y:window.scrollY,top:Math.round(b.top),"
        @"parola:s[i].textContent});})()" of:document];
    NSDictionary *said = [NSJSONSerialization JSONObjectWithData:
        [where dataUsingEncoding:NSUTF8StringEncoding] options:0 error:NULL];

    XCTAssertGreaterThan([said[@"y"] doubleValue], 0.0, @"%@", where);
    XCTAssertEqualWithAccuracy([said[@"top"] doubleValue], 24.0, 4.0,
                               @"%@", where);

    // And a word of -1 — the editor above everything anybody wrote — is
    // the top of the document.
    NSNumber *back = [self askThePreview:
        @"(function(){window.pmdScrollTo(-1);return window.scrollY;})()"
                                      of:document];
    XCTAssertEqual(back.doubleValue, 0.0);
}

- (void)testANewPortableDocumentIsOneFromTheStart
{
    NSError *error = nil;
    NSDocumentController *controller =
        [NSDocumentController sharedDocumentController];
    MPDocument *document = (MPDocument *)[controller
        makeUntitledDocumentOfType:@"com.portablemarkdown.pmd" error:&error];
    XCTAssertNotNil(document, @"%@", error);
    [controller addDocument:document];
    [document makeWindowControllers];
    self.document = document;

    XCTAssertTrue(document.writesPortableMarkdown);
    NSData *data = [document dataOfType:document.fileType error:NULL];
    XCTAssertTrue([[[NSString alloc] initWithData:data
        encoding:NSUTF8StringEncoding] hasPrefix:@"%PMD-0.1\n"]);
}

@end
