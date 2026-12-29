//
//  portable_probe.m
//  MacDown
//
//  What a .pmd becomes, asked outside the application.
//
//  The unit tests ask the reader questions about strings it was handed.
//  This hands it a file, the way a person hands it one, and prints what
//  would end up in the editor — so the control suite can read it.
//
//  Build:  clang -fobjc-arc -framework Cocoa -I MacDown/Code/Utility \
//              -o portable_probe Tools/portable_probe.m \
//              MacDown/Code/Utility/MPPortableMarkdown.m \
//              MacDown/Code/Utility/MPMarkdownText.m
//
//  Use:    portable_probe <file.pmd> [--sections]
//

#import <Cocoa/Cocoa.h>

#import "MPPortableMarkdown.h"


int main(int argc, const char *argv[])
{
    @autoreleasepool {
        if (argc < 2)
        {
            fprintf(stderr, "uso: %s <file.pmd> [--sections]\n", argv[0]);
            return 2;
        }
        NSURL *file = [NSURL fileURLWithPath:@(argv[1])];
        NSData *data = [NSData dataWithContentsOfURL:file];
        if (!data)
        {
            fprintf(stderr, "non letto: %s\n", argv[1]);
            return 3;
        }

        NSError *error = nil;
        MPPortableDocument *document = MPReadPortableMarkdown(data, &error);
        if (!document)
        {
            fprintf(stderr, "%s\n", error.localizedDescription.UTF8String);
            return 1;
        }

        BOOL sections = argc > 2 && strcmp(argv[2], "--sections") == 0;
        if (sections)
        {
            // What the file holds and the document does not: the reader
            // leaves it where it is, and this is how the suite sees that.
            printf("version %s\nassets %lu\nleft %s\n",
                   document.version.UTF8String,
                   (unsigned long)document.assets.count,
                   document.sectionsLeftBehind.count
                       ? [document.sectionsLeftBehind
                              componentsJoinedByString:@" "].UTF8String
                       : "-");
            return 0;
        }
        printf("%s", MPMarkdownFromPortable(document).UTF8String);
    }
    return 0;
}
