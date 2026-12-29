//
//  MPDocumentController.m
//  MacDown
//

#import "MPDocumentController.h"

#import "MPActionLog.h"
#import "MPTextBundle.h"


@implementation MPDocumentController

- (void)openDocumentWithContentsOfURL:(NSURL *)url
                              display:(BOOL)display
                    completionHandler:(void (^)(NSDocument *, BOOL,
                                                NSError *))completion
{
    NSURL *inside = [self documentInsideContainerAt:url error:NULL];
    if (inside)
    {
        MPNote(@"opening %@ from %@", inside.lastPathComponent,
               url.lastPathComponent);
        [super openDocumentWithContentsOfURL:inside display:display
                           completionHandler:completion];
        return;
    }
    [super openDocumentWithContentsOfURL:url display:display
                       completionHandler:completion];
}


/** A new document written as Portable Markdown rather than as Markdown.
 *
 * Which of the two a document is written in is decided when it is made —
 * ⌘N for Markdown, this for the other — or by the file that was opened.
 * It is not a setting: a setting would mean ⌘N doing different things on
 * different days, and the two formats are for different jobs rather than
 * for different people.
 */
- (IBAction)newPortableDocument:(id)sender
{
    NSError *error = nil;
    NSDocument *document = [self makeUntitledDocumentOfType:
        @"com.portablemarkdown.pmd" error:&error];
    if (!document)
    {
        MPNote(@"new portable document: %@", error.localizedDescription);
        [self presentError:error];
        return;
    }
    MPNote(@"new portable document");
    [self addDocument:document];
    [document makeWindowControllers];
    [document showWindows];
}


/** The text file to open for a container, or nil for anything else.
 *
 * A textpack is unpacked into the folder it sits in rather than into a
 * temporary one: a document opened from a temporary folder is a document
 * whose next save goes somewhere nobody will look again.
 */
- (NSURL *)documentInsideContainerAt:(NSURL *)url error:(NSError **)error
{
    if (MPIsTextBundle(url))
    {
        NSURL *text = MPTextBundleTextURL(url);
        if (!text)
        {
            MPNote(@"  no text in %@", url.lastPathComponent);
            [self sayCannotOpen:url because:NSLocalizedString(
                @"This Textbundle holds no text",
                @"A .textbundle with no text.markdown in it")];
        }
        return text;
    }
    if (!MPIsTextPack(url))
        return nil;

    NSError *unpacking = nil;
    NSURL *bundle = MPUnpackTextPack(
        url, url.URLByDeletingLastPathComponent, &unpacking);
    if (!bundle)
    {
        MPNote(@"  not unpacked: %@", unpacking.localizedDescription);
        [self sayCannotOpen:url because:unpacking.localizedDescription];
        return nil;
    }
    MPNote(@"unpacked %@ into %@", url.lastPathComponent,
           bundle.lastPathComponent);
    return MPTextBundleTextURL(bundle);
}


/// Why a container did not open, said where the reader is looking.
- (void)sayCannotOpen:(NSURL *)url because:(NSString *)reason
{
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = [NSString stringWithFormat:NSLocalizedString(
        @"“%@” could not be opened", @"A container that is not one"),
        url.lastPathComponent];
    alert.informativeText = reason ?: @"";
    [alert runModal];
}

@end
