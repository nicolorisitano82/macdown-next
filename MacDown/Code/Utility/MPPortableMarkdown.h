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
//  signature stay in the file — and they are kept, so that saving the
//  document again writes them back exactly as they were found. What this
//  application does not understand it does not throw away.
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


/// A section this application does not model, kept word for word.
@interface MPPortableSection : NSObject
/// `style`, `layout`, `form`, `comments`, `signature`, or whatever else.
@property (readonly, copy, nonatomic) NSString *name;
/// The marker line and everything under it, as it is written in the file.
@property (readonly, copy, nonatomic) NSString *text;
@end


/** What a file held that the document does not, kept for writing it back.
 *
 * A document opened out of a `.pmd` and saved again should be the same
 * file plus the changes somebody made — not the same file minus everything
 * this application has no opinion about.
 */
@interface MPPortableKeepsakes : NSObject
@property (readonly, copy, nonatomic) NSString *version;
@property (readonly, copy, nonatomic)
    NSArray<MPPortableSection *> *sections;
/// The pictures as they were written, with the names the file gave them:
/// a picture that comes back unchanged goes back under its own name.
@property (readonly, copy, nonatomic) NSArray<MPPortableAsset *> *assets;
/// The body as it was read, so that writing can tell whether it changed.
@property (readonly, copy, nonatomic) NSString *body;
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

/// What this application does not model, for writing the file back.
@property (readonly, nonatomic) MPPortableKeepsakes *keepsakes;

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


/// What came of writing a document out as Portable Markdown.
@interface MPPortableWriting : NSObject
/// The file, ready to be written to disk.
@property (readonly, copy, nonatomic) NSData *data;
/// The pictures that stayed addresses, in order, each named once.
///
/// The format says every image must be an `asset:` of the file, so a
/// picture kept on the web makes a file that `pmd check` will complain
/// about. Writing it anyway and saying which ones beats dropping
/// somebody's pictures without telling them.
@property (readonly, copy, nonatomic) NSArray<NSString *> *addressesKept;
/// The front-matter lines that could not become metadata, as written.
@property (readonly, copy, nonatomic) NSArray<NSString *> *metadataLeftOut;
/// The sections that were not written back, by name.
///
/// A recorded layout and a signature are *about* a body: once the text has
/// changed they describe something that is no longer there, and keeping
/// them would make a file claiming to be laid out and signed when it is
/// neither. Everything else this application does not model is written
/// back word for word.
@property (readonly, copy, nonatomic) NSArray<NSString *> *sectionsDropped;
@end


/** The document written as Portable Markdown.
 *
 * The front matter becomes `%PMD:meta`, the text becomes `%PMD:body` with
 * the lines that would read as markers escaped, and every picture the
 * document points at — a file beside it, or a `data:` URL in the text —
 * becomes an `%PMD:asset` section of its own, with the link pointed at it.
 * One file, carrying everything, which is what the format is for.
 *
 * `kept` is what a `.pmd` this document came from held and this one does
 * not model; nil for a document that was Markdown until now.
 */
extern MPPortableWriting *MPWritePortableMarkdown(NSString *markdown,
                                                  NSURL *documentURL,
                                                  MPPortableKeepsakes *kept);
