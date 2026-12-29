//
//  MPPortableMarkdown.h
//  MacDown
//
//  Reading a Portable Markdown document (`.pmd`).
//
//  PMD is neither an archive nor a folder: it is **one text file**. It
//  opens with `%PMD-0.1`, closes with `%PMD:end`, and in between it holds
//  sections whose lines begin with `%PMD:` — `meta`, `body`, and every
//  picture the document uses written into it as a base64 `asset` section.
//  The point of it is a document that carries everything and still reads
//  in a text editor. It is a draft: <https://portablemarkdown.com>.
//
//  What is read here is **the body**. The format's own layout document
//  says it plainly — a program that wants the content reads the body — so
//  the style, the recorded layout, the form, the comments and the
//  signature stay in the file and do not come into the document. That is
//  also why a `.pmd` opens read only: this application can read the
//  format and cannot write it, and a save that dropped half the file
//  would be worse than no save at all.
//

#import <Cocoa/Cocoa.h>


extern NSString * const MPPortableMarkdownErrorDomain;

typedef NS_ENUM(NSInteger, MPPortableMarkdownError) {
    /// It does not open with `%PMD-`: it is not a document of this format.
    MPPortableMarkdownErrorNotPortable = 1,
    /// No body, which is the one section a reader cannot do without.
    MPPortableMarkdownErrorNoBody,
    /// Not UTF-8, which is the only encoding the format allows.
    MPPortableMarkdownErrorNotUTF8,
};


/// A picture — or any other file — written inside the document.
@interface MPPortableAsset : NSObject
/// The name the body calls it by: `asset:<identifier>`.
@property (readonly, copy, nonatomic) NSString *identifier;
/// The type its section line declares, say `image/png`.
@property (readonly, copy, nonatomic) NSString *mediaType;
/// The bytes, decoded already if they were base64.
@property (readonly, copy, nonatomic) NSData *data;
/// Nil, or why those bytes could not be read.
@property (readonly, copy, nonatomic) NSString *problem;
@end


/// A `.pmd` read: its version, its metadata, its body, its pictures.
@interface MPPortableDocument : NSObject

/// What the first line said, say `0.1`.
@property (readonly, copy, nonatomic) NSString *version;

/// The metadata in the order it is written, key and value, repeats and
/// all: `author` may be there three times, and the order is the document's.
@property (readonly, copy, nonatomic)
    NSArray<NSArray<NSString *> *> *metadata;

/// The body, with the `\%PMD:` escaping already undone.
@property (readonly, copy, nonatomic) NSString *body;

/// The pictures, in the order they are written.
@property (readonly, copy, nonatomic) NSArray<MPPortableAsset *> *assets;

/// The names of the sections that stay in the file rather than coming into
/// the document — `style`, `layout`, `form`, `comments`, `signature` — in
/// order, each named once.
@property (readonly, copy, nonatomic) NSArray<NSString *> *sectionsLeftBehind;

/// The picture by that name, or nil.
- (MPPortableAsset *)assetNamed:(NSString *)identifier;

/// The first value for that key, or nil.
- (NSString *)firstValueFor:(NSString *)key;

@end


/// Whether those bytes open like a Portable Markdown document.
///
/// The first line, not the extension: `.pmd` is Adobe PageMaker's extension
/// too, and the specification says itself that what identifies a PMD file
/// is that line.
extern BOOL MPIsPortableMarkdown(NSData *data);

/// The same for a file on disk, reading only its first bytes.
extern BOOL MPIsPortableMarkdownAt(NSURL *url);

/** Reads the document, or says why not.
 *
 * Reads rather than validates. The specification lists some thirty errors
 * a file can carry and not one of them stops a reader from showing a
 * person what their document says — so a stray `\r`, a section out of
 * order, or an `asset:` that leads nowhere do not stop the reading. Only
 * a missing `%PMD-` line or a missing body do, because then there is
 * nothing to open.
 */
extern MPPortableDocument *MPReadPortableMarkdown(NSData *data,
                                                  NSError **error);

/** The document as Markdown, ready to be opened in an editor.
 *
 * The metadata becomes front matter, which this application already knows
 * how to show and to leave out of a preview, and every `asset:<id>`
 * becomes the picture itself, written as a `data:` URL. The pictures are
 * then visible without writing anything to anybody's disk, which is the
 * right thing to do while merely *opening* a file that is not ours.
 *
 * An `asset:` whose picture is missing is left as it was written: saying
 * it is missing is more honest than showing a broken image.
 */
extern NSString *MPMarkdownFromPortable(MPPortableDocument *document);
