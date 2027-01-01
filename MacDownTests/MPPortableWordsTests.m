//
//  MPPortableWordsTests.m
//  MacDownTests
//
//  The walk that puts a word drawn on a page back on the source.
//

#import <XCTest/XCTest.h>
#import "MPPortableWords.h"


@interface MPPortableWordsTests : XCTestCase
@end

@implementation MPPortableWordsTests

/** The range the walk gave word number `index`, as text. */
- (NSString *)in:(NSString *)source place:(NSUInteger)index
              of:(NSArray<NSValue *> *)places
{
    NSRange range = [places[index] rangeValue];
    if (range.location == NSNotFound)
        return nil;
    return [source substringWithRange:range];
}

- (void)testEveryWordOfAPlainParagraphLandsOnItsOwn
{
    NSString *source = @"Il documento resta il documento.";
    NSArray *drawn = @[@"Il", @"documento", @"resta", @"il", @"documento."];
    NSArray<NSValue *> *places = MPPortableWordPlaces(drawn, source);

    XCTAssertEqual(places.count, drawn.count);
    XCTAssertEqualObjects([self in:source place:0 of:places], @"Il");
    XCTAssertEqualObjects([self in:source place:1 of:places], @"documento");
    XCTAssertEqualObjects([self in:source place:2 of:places], @"resta");
    // The fourth word is the second "il": its place is the later one.
    XCTAssertEqual([places[3] rangeValue].location, (NSUInteger)19);
    XCTAssertEqual([places[4] rangeValue].location, (NSUInteger)22);
}

- (void)testTheSecondTimeAWordOccursIsNotTheFirst
{
    NSString *source = @"prova e poi prova ancora";
    NSArray *drawn = @[@"prova", @"e", @"poi", @"prova", @"ancora"];
    NSArray<NSValue *> *places = MPPortableWordPlaces(drawn, source);

    XCTAssertEqual([places[0] rangeValue].location, (NSUInteger)0);
    XCTAssertEqual([places[3] rangeValue].location, (NSUInteger)12);
}

- (void)testTheMarkersAroundAWordAreNotPartOfIt
{
    NSString *source = @"Una parola **grassetta** qui.";
    NSArray *drawn = @[@"Una", @"parola", @"grassetta", @"qui."];
    NSArray<NSValue *> *places = MPPortableWordPlaces(drawn, source);

    XCTAssertEqualObjects([self in:source place:2 of:places], @"grassetta");
}

- (void)testTheAddressInsideALinkIsWalkedPast
{
    NSString *source = @"Vedi [il sito](https://esempio.invalid/pagina) oggi.";
    NSArray *drawn = @[@"Vedi", @"il", @"sito", @"oggi."];
    NSArray<NSValue *> *places = MPPortableWordPlaces(drawn, source);

    XCTAssertEqualObjects([self in:source place:3 of:places], @"oggi");
    XCTAssertEqual([places[3] rangeValue].location,
                   [source rangeOfString:@"oggi"].location);
}

- (void)testAWordTheWriterNeverWroteIsNotPlaced
{
    // A page number in a footer, with the only "7" of the document far
    // enough ahead that taking it would drag the anchor with it.
    NSString *source = @"Uno due tre quattro cinque sei 7 otto";
    NSArray<NSValue *> *places = MPPortableWordPlaces(@[@"7"], source);

    XCTAssertEqual([places[0] rangeValue].location, (NSUInteger)NSNotFound);
}

- (void)testAWordOfOneLetterIsTakenWhereItIsExpected
{
    NSString *source = @"a casa";
    NSArray<NSValue *> *places = MPPortableWordPlaces(@[@"a", @"casa"], source);

    XCTAssertEqual([places[0] rangeValue].location, (NSUInteger)0);
    XCTAssertEqual([places[1] rangeValue].location, (NSUInteger)2);
}

- (void)testAWordTooFarAheadIsLeftAlone
{
    NSMutableString *source = [NSMutableString string];
    for (NSUInteger i = 0; i < 100; i++)
        [source appendFormat:@"riempitivo%lu ", (unsigned long)i];
    [source appendString:@"bersaglio"];

    NSArray<NSValue *> *places =
        MPPortableWordPlaces(@[@"bersaglio"], source);
    XCTAssertEqual([places[0] rangeValue].location, (NSUInteger)NSNotFound);
}

- (void)testAWordOfPunctuationAloneIsPlacedNowhere
{
    NSString *source = @"prima — dopo";
    NSArray<NSValue *> *places =
        MPPortableWordPlaces(@[@"prima", @"—", @"dopo"], source);

    XCTAssertEqual([places[1] rangeValue].location, (NSUInteger)NSNotFound);
    XCTAssertEqualObjects([self in:source place:2 of:places], @"dopo");
}

- (void)testAnUnplacedWordDoesNotMoveTheOnesAfterIt
{
    NSString *source = @"alfa beta gamma";
    NSArray<NSValue *> *places =
        MPPortableWordPlaces(@[@"alfa", @"•", @"beta", @"gamma"], source);

    XCTAssertEqual([places[2] rangeValue].location, (NSUInteger)5);
    XCTAssertEqual([places[3] rangeValue].location, (NSUInteger)10);
}

- (void)testAWordThePageDrewAsOneAndTheSourceWroteAsThreeIsOnePlace
{
    NSString *source = @"chiama den.div_euclid(2) e prosegue";
    NSArray<NSValue *> *places =
        MPPortableWordPlaces(@[@"chiama", @"den.div_euclid(2)"], source);

    XCTAssertEqualObjects([self in:source place:1 of:places],
                          @"den.div_euclid(2");
}

- (void)testACaretInAWordFindsThatWord
{
    NSString *source = @"prova e poi prova ancora";
    NSArray *drawn = @[@"prova", @"e", @"poi", @"prova", @"ancora"];
    NSArray<NSValue *> *places = MPPortableWordPlaces(drawn, source);

    XCTAssertEqual(MPPortableWordAt(places, 13), (NSUInteger)3);
    XCTAssertEqual(MPPortableWordAt(places, 0), (NSUInteger)0);
}

- (void)testACaretBetweenTwoWordsFindsTheOneBefore
{
    NSString *source = @"prova e poi prova ancora";
    NSArray *drawn = @[@"prova", @"e", @"poi", @"prova", @"ancora"];
    NSArray<NSValue *> *places = MPPortableWordPlaces(drawn, source);

    XCTAssertEqual(MPPortableWordAt(places, 11), (NSUInteger)2);
}

- (void)testACaretBeforeEveryPlacedWordFindsNone
{
    NSArray<NSValue *> *places = MPPortableWordPlaces(@[@"•", @"dopo"],
                                                      @"   dopo");
    XCTAssertEqual(MPPortableWordAt(places, 0), (NSUInteger)NSNotFound);
}

- (void)testADocumentOfThousandsOfWordsIsWalkedOnce
{
    NSMutableString *source = [NSMutableString string];
    NSMutableArray *drawn = [NSMutableArray array];
    for (NSUInteger i = 0; i < 4000; i++)
    {
        [source appendFormat:@"parola%lu ", (unsigned long)i];
        [drawn addObject:[NSString stringWithFormat:@"parola%lu", (unsigned long)i]];
    }

    NSDate *began = [NSDate date];
    NSArray<NSValue *> *places = MPPortableWordPlaces(drawn, source);
    NSTimeInterval took = -[began timeIntervalSinceNow];

    XCTAssertEqual(places.count, (NSUInteger)4000);
    XCTAssertEqual([places[3999] rangeValue].location,
                   [source rangeOfString:@"parola3999"].location);
    // Walked, not searched: a walk of four thousand words is instant, and
    // a search that started over for each of them would not be.
    XCTAssertLessThan(took, 0.5);
}

- (void)testALineOfContentsDoesNotStealTheHeadingItQuotes
{
    // The contents at the top name a heading that is four hundred words
    // down. The walk must not take the one for the other, and it must not
    // lose its place over it: the body after the contents still lands.
    NSMutableString *source = [NSMutableString stringWithString:@"# Relazione\n\n"];
    for (NSUInteger i = 0; i < 200; i++)
        [source appendFormat:@"testo%lu ", (unsigned long)i];
    [source appendString:@"\n\n## Conclusioni\n\nLe conclusioni sono queste.\n"];

    // What a page shows: the title, the line of contents with its page
    // number, then the body.
    NSArray<NSValue *> *places = MPPortableWordPlaces(@[@"Relazione",
                                                        @"Conclusioni",
                                                        @"2",
                                                        @"testo0",
                                                        @"testo1"],
                                                      source);

    XCTAssertEqual([places[1] rangeValue].location, (NSUInteger)NSNotFound);
    XCTAssertEqual([places[2] rangeValue].location, (NSUInteger)NSNotFound);
    XCTAssertEqual([places[3] rangeValue].location,
                   [source rangeOfString:@"testo0"].location);
    XCTAssertEqual([places[4] rangeValue].location,
                   [source rangeOfString:@"testo1"].location);
}

@end
