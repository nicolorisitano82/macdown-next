//
//  MPPortableWords.h
//  MacDown
//
//  Putting the words drawn on a page back on the source they came from.
//
//  The pages of a Portable Markdown document are drawn by the format's own
//  implementation, which hands back, for each page, the words it placed:
//  the text, the face, where the word sits and how big it is. What it does
//  not hand back is where in the document each word came from — by the
//  time a word has a position on a page it has been through line breaking,
//  justification and page numbering, and the link to the source is gone.
//
//  So it is put back here. The one property that makes it tractable is
//  that both sequences run in the same direction: the words of page two
//  come after the words of page one, and the source they were drawn from
//  comes after the source page one was drawn from. The search therefore
//  never looks backwards and never starts over — it walks both sequences
//  once, keeping an anchor in the source, which is what keeps the fifth
//  "document" of a document apart from the first.
//
//  What is matched is not the word as drawn but the letters and digits in
//  it. The source says `**grassetto**,` and the page shows `grassetto,`;
//  the asterisks and the comma are noise to both. A word made of nothing
//  but punctuation — a dash, a bullet — matches nothing and is left alone.
//
//  Words the document never wrote are the reason for the window. A table
//  of contents, a page number, a heading repeated in a running head: the
//  implementation drew them, the writer did not type them, and the nearest
//  thing that looks like them may be four pages further on. Rather than
//  send the caret there, a word that does not turn up within
//  `kMPPortableWordWindow` words of the anchor is reported as unplaced,
//  and the anchor stays where it was so the words after it still land.
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/** How far ahead of the anchor a drawn word is looked for, in words.
 *
 * Wide enough for what the source holds and the page does not show — the
 * address inside a link, a fence's language, a key in the front matter —
 * and far too narrow to reach a heading that a table of contents is
 * quoting from the other end of the document.
 */
extern const NSUInteger kMPPortableWordWindow;


/** Where each drawn word sits in `source`, in the order they were drawn.
 *
 * One range per word of `words`, so the answer can be indexed by the
 * number the page uses. A word that could not be placed — drawn but never
 * written, or written too far from where the walk had got to — comes back
 * as `{NSNotFound, 0}`: an unplaced word does nothing when it is clicked,
 * which is the one behaviour that cannot put the caret in the wrong
 * sentence.
 */
extern NSArray<NSValue *> *MPPortableWordPlaces(NSArray<NSString *> *words,
                                                NSString *source);


/** Which drawn word a place in the source belongs to.
 *
 * The other direction: the caret is somewhere in the editor and the page
 * has to mark the word it is in. The word whose range holds `offset`, or
 * else the last one that begins before it — a caret in the middle of the
 * asterisks of an emphasis, or on the space between two words, still has
 * an answer. `NSNotFound` when no word was placed before it at all.
 */
extern NSUInteger MPPortableWordAt(NSArray<NSValue *> *places,
                                   NSUInteger offset);

NS_ASSUME_NONNULL_END
