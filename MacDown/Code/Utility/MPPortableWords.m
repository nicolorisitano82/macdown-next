//
//  MPPortableWords.m
//  MacDown
//

#import "MPPortableWords.h"

const NSUInteger kMPPortableWordWindow = 40;


/** The letters and digits of `text`, lowercased, in the order they occur.
 *
 * `places` collects where each one sits, when the caller wants to know.
 * Everything else is dropped: the asterisks of an emphasis, the brackets
 * of a link, the comma after a word. Both sides of the walk are reduced
 * this way, so both sides lose the same things.
 */
static NSArray<NSString *> *MPPortableCores(NSString *text,
                                            NSMutableArray<NSValue *> *places)
{
    static NSCharacterSet *letters = nil;
    static NSCharacterSet *rest = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        letters = [NSCharacterSet alphanumericCharacterSet];
        rest = letters.invertedSet;
    });

    NSMutableArray<NSString *> *cores = [NSMutableArray array];
    NSUInteger at = 0;
    NSUInteger length = text.length;
    while (at < length)
    {
        NSRange begin = [text rangeOfCharacterFromSet:letters options:0
                                                range:NSMakeRange(at, length - at)];
        if (begin.location == NSNotFound)
            break;

        NSUInteger from = begin.location;
        NSRange stop = [text rangeOfCharacterFromSet:rest options:0
                                               range:NSMakeRange(from, length - from)];
        NSUInteger to = stop.location == NSNotFound ? length : stop.location;

        NSRange word = NSMakeRange(from, to - from);
        [cores addObject:[text substringWithRange:word].lowercaseString];
        [places addObject:[NSValue valueWithRange:word]];
        at = to;
    }
    return cores;
}


NSArray<NSValue *> *MPPortableWordPlaces(NSArray<NSString *> *words,
                                         NSString *source)
{
    NSMutableArray<NSValue *> *spots = [NSMutableArray array];
    NSArray<NSString *> *tokens = MPPortableCores(source ?: @"", spots);
    NSUInteger count = tokens.count;

    NSValue *nowhere = [NSValue valueWithRange:NSMakeRange(NSNotFound, 0)];
    NSMutableArray<NSValue *> *places =
        [NSMutableArray arrayWithCapacity:words.count];
    NSUInteger anchor = 0;

    for (id drawn in words)
    {
        if (![drawn isKindOfClass:[NSString class]])
        {
            [places addObject:nowhere];
            continue;
        }

        NSMutableArray<NSValue *> *ignored = [NSMutableArray array];
        NSArray<NSString *> *cores = MPPortableCores(drawn, ignored);
        if (!cores.count)
        {
            // A bullet, a dash, a page number's bracket: drawn, never
            // written, and nothing to look for.
            [places addObject:nowhere];
            continue;
        }

        NSString *first = cores.firstObject;
        NSUInteger limit = MIN(count, anchor + kMPPortableWordWindow);
        NSUInteger at = NSNotFound;
        for (NSUInteger i = anchor; i < limit; i++)
        {
            if ([tokens[i] isEqualToString:first])
            {
                at = i;
                break;
            }
        }

        // A word of a single letter or digit is believed only where it was
        // expected. "3" in a page's footer would otherwise find the "3" of
        // a measurement two paragraphs on, take the anchor with it, and
        // leave every word after it looking in the wrong place. Where the
        // text really does run "a", the next word in the source is where
        // it is, so the rule costs nothing.
        BOOL trusted = (at != NSNotFound)
            && (first.length > 1 || at == anchor);
        if (!trusted)
        {
            [places addObject:nowhere];
            continue;
        }

        // `div_euclid(2` is three words to this walk and one word to the
        // page. The rest of them have to follow immediately, or what was
        // found is a different word that happens to start the same way.
        NSUInteger matched = 1;
        while (matched < cores.count && at + matched < count
               && [tokens[at + matched] isEqualToString:cores[matched]])
            matched++;

        NSRange begins = [spots[at] rangeValue];
        NSRange ends = [spots[at + matched - 1] rangeValue];
        [places addObject:[NSValue valueWithRange:
            NSMakeRange(begins.location, NSMaxRange(ends) - begins.location)]];
        anchor = at + matched;
    }
    return places;
}


NSUInteger MPPortableWordAt(NSArray<NSValue *> *places, NSUInteger offset)
{
    NSUInteger best = NSNotFound;
    NSUInteger count = places.count;
    for (NSUInteger i = 0; i < count; i++)
    {
        NSRange range = [places[i] rangeValue];
        if (range.location == NSNotFound)
            continue;
        if (NSLocationInRange(offset, range))
            return i;
        if (range.location > offset)
            break;      // The places only move forward: so does this.
        best = i;
    }
    return best;
}
