#import "SLUpdateDialogViewController.h"
#import "SLLabel.h"
#import "SLMarkdownBlocks.h"
#import "SLCourseColorUtil.h"
#import "SLLocalize.h"

typedef enum {
    SLUpdateDialogStateAvailable,
    SLUpdateDialogStateDownloading,
    SLUpdateDialogStateInstalling,
    SLUpdateDialogStateFailed
} SLUpdateDialogState;

@interface SLUpdateDialogViewController ()
@property (nonatomic, retain) UIView *dimView;
@property (nonatomic, retain) UIView *cardView;
@property (nonatomic, retain) UILabel *titleLabel;
@property (nonatomic, retain) UIScrollView *contentScroll;
@property (nonatomic, retain) UIProgressView *progressView;
@property (nonatomic, retain) UILabel *progressLabel;
@property (nonatomic, retain) UIView *buttonBar;

@property (nonatomic, assign) SLUpdateDialogState state;
@property (nonatomic, copy) NSString *version;
@property (nonatomic, copy) NSString *changelog;
@property (nonatomic, copy) NSString *url;
@property (nonatomic, copy) NSString *failMessage;
@property (nonatomic, assign) NSInteger percent;

- (void)relayout;
- (CGFloat)layoutBlock:(NSDictionary *)block atY:(CGFloat)y width:(CGFloat)w palette:(SLThemePalette *)pal;
- (NSAttributedString *)attributedInline:(NSString *)text baseFont:(UIFont *)baseFont textColor:(UIColor *)textColor accentColor:(UIColor *)accentColor;
- (UIButton *)makeButtonTitle:(NSString *)title primary:(BOOL)primary target:(id)target action:(SEL)action;
@end

@implementation SLUpdateDialogViewController

- (void)dealloc {
    [_dimView release];
    [_cardView release];
    [_titleLabel release];
    [_contentScroll release];
    [_progressView release];
    [_progressLabel release];
    [_buttonBar release];
    [_version release];
    [_changelog release];
    [_url release];
    [_failMessage release];
    [_onDownload release];
    [_onCancelDownload release];
    [_onRetry release];
    [_onDismiss release];
    [super dealloc];
}

- (void)loadView {
    CGRect screen = [UIScreen mainScreen].bounds;
    UIView *root = [[UIView alloc] initWithFrame:screen];
    root.backgroundColor = [UIColor clearColor];
    self.view = root;
    [root release];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;

    self.dimView = [[[UIView alloc] initWithFrame:self.view.bounds] autorelease];
    self.dimView.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.45];
    self.dimView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    UITapGestureRecognizer *tap = [[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(dimTapped)] autorelease];
    [self.dimView addGestureRecognizer:tap];
    [self.view addSubview:self.dimView];

    CGFloat cardW = MIN(340.0, self.view.bounds.size.width - 40.0);
    self.cardView = [[[UIView alloc] initWithFrame:CGRectMake((self.view.bounds.size.width - cardW) / 2.0, 0, cardW, 10)] autorelease];
    self.cardView.backgroundColor = [SLCourseColorUtil currentPalette].surface ?: [UIColor whiteColor];
    self.cardView.layer.cornerRadius = 18.0;
    self.cardView.layer.masksToBounds = YES;
    [self.view addSubview:self.cardView];

    self.titleLabel = [[[SLLabel alloc] initWithFrame:CGRectMake(20, 18, cardW - 40, 26)] autorelease];
    self.titleLabel.font = [UIFont boldSystemFontOfSize:18.0];
    self.titleLabel.textColor = [SLCourseColorUtil currentPalette].textPrimary ?: [UIColor blackColor];
    self.titleLabel.numberOfLines = 1;
    [self.cardView addSubview:self.titleLabel];

    self.contentScroll = [[[UIScrollView alloc] initWithFrame:CGRectMake(20, 52, cardW - 40, 260)] autorelease];
    [self.cardView addSubview:self.contentScroll];

    self.buttonBar = [[[UIView alloc] initWithFrame:CGRectMake(0, 0, cardW, 56)] autorelease];
    [self.cardView addSubview:self.buttonBar];

    [self relayout];
}

- (void)dimTapped {
    if (self.state == SLUpdateDialogStateDownloading) return; // 下载中点背景不关闭
    if (self.onDismiss) self.onDismiss();
}

- (UIButton *)makeButtonTitle:(NSString *)title primary:(BOOL)primary target:(id)target action:(SEL)action {
    UIButton *btn = [UIButton buttonWithType:UIButtonTypeCustom];
    btn.titleLabel.font = [UIFont boldSystemFontOfSize:15.0];
    SLThemePalette *pal = [SLCourseColorUtil currentPalette];
    if (primary) {
        btn.backgroundColor = pal.primary ?: [UIColor colorWithRed:0.35 green:0.45 blue:0.9 alpha:1.0];
        [btn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    } else {
        btn.backgroundColor = pal.secondaryContainer ?: [UIColor colorWithWhite:0.9 alpha:1.0];
        [btn setTitleColor:(pal.onSecondaryContainer ?: pal.textPrimary) forState:UIControlStateNormal];
    }
    btn.layer.cornerRadius = 10.0;
    [btn setTitle:title forState:UIControlStateNormal];
    [btn addTarget:target action:action forControlEvents:UIControlEventTouchUpInside];
    return btn;
}

#pragma mark - Public state setters

- (void)showUpdateAvailableVersion:(NSString *)version changelog:(NSString *)changelog url:(NSString *)url {
    self.state = SLUpdateDialogStateAvailable;
    self.version = version; self.changelog = changelog; self.url = url;
    [self relayout];
}

- (void)showDownloadingProgress:(NSInteger)percent {
    self.state = SLUpdateDialogStateDownloading;
    self.percent = percent;
    [self relayout];
}

- (void)showInstalling {
    self.state = SLUpdateDialogStateInstalling;
    [self relayout];
}

- (void)showFailedMessage:(NSString *)message version:(NSString *)version changelog:(NSString *)changelog url:(NSString *)url {
    self.state = SLUpdateDialogStateFailed;
    self.failMessage = message; self.version = version; self.changelog = changelog; self.url = url;
    [self relayout];
}

#pragma mark - Layout / rendering

- (void)relayout {
    if (!self.cardView) return; // view 还没加载
    SLThemePalette *pal = [SLCourseColorUtil currentPalette];

    switch (self.state) {
        case SLUpdateDialogStateInstalling:
            self.titleLabel.text = SLL(@"下载完成");
            break;
        case SLUpdateDialogStateDownloading:
            self.titleLabel.text = [NSString stringWithFormat:SLL(@"下载中 %ld%%"), (long)self.percent];
            break;
        default:
            self.titleLabel.text = [NSString stringWithFormat:SLL(@"发现新版本 v%@"), self.version ?: @""];
            break;
    }

    for (UIView *v in self.contentScroll.subviews) [v removeFromSuperview];
    for (UIView *v in self.buttonBar.subviews) [v removeFromSuperview];

    CGFloat w = self.contentScroll.bounds.size.width;
    CGFloat y = 4.0;

    if (self.state == SLUpdateDialogStateFailed) {
        UILabel *errLbl = [[[SLLabel alloc] initWithFrame:CGRectMake(0, y, w, 0)] autorelease];
        errLbl.numberOfLines = 0;
        errLbl.font = [UIFont systemFontOfSize:13.5];
        errLbl.textColor = [UIColor colorWithRed:0.8 green:0.2 blue:0.2 alpha:1.0];
        errLbl.text = [NSString stringWithFormat:SLL(@"下载失败：%@"), self.failMessage ?: @""];
        CGSize sz = [errLbl.text sizeWithFont:errLbl.font constrainedToSize:CGSizeMake(w, 200) lineBreakMode:NSLineBreakByWordWrapping];
        errLbl.frame = CGRectMake(0, y, w, sz.height);
        [self.contentScroll addSubview:errLbl];
        y += sz.height + 10.0;
    }

    if (self.state == SLUpdateDialogStateDownloading) {
        self.progressView = [[[UIProgressView alloc] initWithProgressViewStyle:UIProgressViewStyleDefault] autorelease];
        self.progressView.frame = CGRectMake(0, y, w, 4);
        self.progressView.progress = self.percent / 100.0;
        self.progressView.progressTintColor = pal.primary;
        [self.contentScroll addSubview:self.progressView];
        y += 20.0;
    }

    if (self.state == SLUpdateDialogStateInstalling) {
        UILabel *lbl = [[[SLLabel alloc] initWithFrame:CGRectMake(0, y, w, 40)] autorelease];
        lbl.numberOfLines = 0;
        lbl.font = [UIFont systemFontOfSize:13.5];
        lbl.textColor = pal.textSecondary;
        lbl.text = SLL(@"请在「打开方式」中选择签装工具(如 TrollStore / AltStore / Filza)完成安装。");
        CGSize sz = [lbl.text sizeWithFont:lbl.font constrainedToSize:CGSizeMake(w, 200) lineBreakMode:NSLineBreakByWordWrapping];
        lbl.frame = CGRectMake(0, y, w, sz.height);
        [self.contentScroll addSubview:lbl];
        y += sz.height + 10.0;
    }

    if (self.changelog.length > 0 && self.state != SLUpdateDialogStateDownloading) {
        for (NSDictionary *block in [SLMarkdownBlocks parse:self.changelog]) {
            y = [self layoutBlock:block atY:y width:w palette:pal];
        }
    }

    self.contentScroll.contentSize = CGSizeMake(w, y + 6.0);

    // 按钮
    CGFloat bw = self.buttonBar.bounds.size.width;
    switch (self.state) {
        case SLUpdateDialogStateAvailable: {
            UIButton *cancel = [self makeButtonTitle:SLL(@"取消") primary:NO target:self action:@selector(cancelTapped)];
            cancel.frame = CGRectMake(0, 4, (bw - 12) / 2.0, 44);
            UIButton *download = [self makeButtonTitle:SLL(@"下载") primary:YES target:self action:@selector(downloadTapped)];
            download.frame = CGRectMake(cancel.frame.size.width + 12, 4, (bw - 12) / 2.0, 44);
            [self.buttonBar addSubview:cancel];
            [self.buttonBar addSubview:download];
            break;
        }
        case SLUpdateDialogStateDownloading: {
            UIButton *cancel = [self makeButtonTitle:SLL(@"取消") primary:NO target:self action:@selector(cancelDownloadTapped)];
            cancel.frame = CGRectMake(0, 4, bw, 44);
            [self.buttonBar addSubview:cancel];
            break;
        }
        case SLUpdateDialogStateFailed: {
            UIButton *cancel = [self makeButtonTitle:SLL(@"取消") primary:NO target:self action:@selector(cancelTapped)];
            cancel.frame = CGRectMake(0, 4, (bw - 12) / 2.0, 44);
            UIButton *retry = [self makeButtonTitle:SLL(@"重试") primary:YES target:self action:@selector(retryTapped)];
            retry.frame = CGRectMake(cancel.frame.size.width + 12, 4, (bw - 12) / 2.0, 44);
            [self.buttonBar addSubview:cancel];
            [self.buttonBar addSubview:retry];
            break;
        }
        case SLUpdateDialogStateInstalling:
            break; // 无按钮, 等用户在「打开方式」里操作
    }

    CGFloat maxContentH = 280.0;
    CGFloat contentH = MIN(maxContentH, self.contentScroll.contentSize.height);
    self.contentScroll.frame = CGRectMake(20, 52, w, contentH);
    CGFloat buttonBarH = (self.state == SLUpdateDialogStateInstalling) ? 0 : 66.0;
    self.buttonBar.frame = CGRectMake(0, 52 + contentH + 8, self.cardView.bounds.size.width, buttonBarH);

    CGFloat cardH = 52 + contentH + 8 + buttonBarH + 14;
    CGRect cf = self.cardView.frame;
    cf.size.height = cardH;
    cf.origin.y = MAX(40.0, (self.view.bounds.size.height - cardH) / 2.0);
    self.cardView.frame = cf;
}

- (CGFloat)layoutBlock:(NSDictionary *)block atY:(CGFloat)y width:(CGFloat)w palette:(SLThemePalette *)pal {
    NSString *type = block[@"type"];
    if ([type isEqualToString:@"heading"]) {
        NSInteger level = [block[@"level"] integerValue];
        CGFloat fontSize = level <= 1 ? 17.0 : (level == 2 ? 15.5 : 14.0);
        UILabel *lbl = [[[SLLabel alloc] initWithFrame:CGRectMake(0, y + 8, w, 0)] autorelease];
        lbl.numberOfLines = 0;
        lbl.font = [UIFont boldSystemFontOfSize:fontSize];
        lbl.textColor = pal.textPrimary;
        NSString *headingText = block[@"text"] ?: @"";
        lbl.attributedText = [self attributedInline:headingText baseFont:lbl.font textColor:pal.textPrimary accentColor:pal.primary];
        CGSize sz = [headingText sizeWithFont:lbl.font constrainedToSize:CGSizeMake(w, 400) lineBreakMode:NSLineBreakByWordWrapping];
        lbl.frame = CGRectMake(0, y + 8, w, MAX(sz.height, fontSize + 4));
        [self.contentScroll addSubview:lbl];
        return y + 8 + lbl.frame.size.height + 2;
    } else if ([type isEqualToString:@"bullet"]) {
        CGFloat cy = y + 2;
        for (NSString *item in block[@"items"]) {
            UILabel *dot = [[[SLLabel alloc] initWithFrame:CGRectMake(0, cy, 14, 18)] autorelease];
            dot.text = @"•"; dot.font = [UIFont systemFontOfSize:13.0]; dot.textColor = pal.primary;
            [self.contentScroll addSubview:dot];
            UILabel *lbl = [[[SLLabel alloc] initWithFrame:CGRectMake(16, cy, w - 16, 0)] autorelease];
            lbl.numberOfLines = 0;
            lbl.font = [UIFont systemFontOfSize:13.5];
            lbl.textColor = pal.textSecondary;
            lbl.attributedText = [self attributedInline:item baseFont:lbl.font textColor:pal.textSecondary accentColor:pal.primary];
            CGSize sz = [(item ?: @"") sizeWithFont:lbl.font constrainedToSize:CGSizeMake(w - 16, 400) lineBreakMode:NSLineBreakByWordWrapping];
            lbl.frame = CGRectMake(16, cy, w - 16, MAX(sz.height, 18));
            [self.contentScroll addSubview:lbl];
            cy += lbl.frame.size.height + 4;
        }
        return cy + 2;
    } else { // paragraph
        UILabel *lbl = [[[SLLabel alloc] initWithFrame:CGRectMake(0, y + 2, w, 0)] autorelease];
        lbl.numberOfLines = 0;
        lbl.font = [UIFont systemFontOfSize:13.5];
        lbl.textColor = pal.textSecondary;
        NSString *paraText = block[@"text"] ?: @"";
        lbl.attributedText = [self attributedInline:paraText baseFont:lbl.font textColor:pal.textSecondary accentColor:pal.primary];
        CGSize sz = [paraText sizeWithFont:lbl.font constrainedToSize:CGSizeMake(w, 400) lineBreakMode:NSLineBreakByWordWrapping];
        lbl.frame = CGRectMake(0, y + 2, w, MAX(sz.height, 16));
        [self.contentScroll addSubview:lbl];
        return y + 2 + lbl.frame.size.height + 4;
    }
}

/** 行内粗体/代码/链接 -> NSAttributedString（iOS6 UILabel 已支持 attributedText）。 */
- (NSAttributedString *)attributedInline:(NSString *)text baseFont:(UIFont *)baseFont textColor:(UIColor *)textColor accentColor:(UIColor *)accentColor {
    NSMutableAttributedString *out = [[[NSMutableAttributedString alloc] init] autorelease];
    for (NSDictionary *span in [SLMarkdownBlocks parseInline:text]) {
        NSString *stype = span[@"type"];
        NSString *stext = span[@"text"] ?: @"";
        NSDictionary *attrs = nil;
        if ([stype isEqualToString:@"bold"]) {
            attrs = @{NSFontAttributeName: [UIFont boldSystemFontOfSize:baseFont.pointSize], NSForegroundColorAttributeName: textColor};
        } else if ([stype isEqualToString:@"code"]) {
            attrs = @{NSFontAttributeName: [UIFont fontWithName:@"Menlo" size:baseFont.pointSize] ?: baseFont, NSForegroundColorAttributeName: textColor};
        } else if ([stype isEqualToString:@"link"]) {
            attrs = @{NSFontAttributeName: baseFont, NSForegroundColorAttributeName: accentColor, NSUnderlineStyleAttributeName: @(NSUnderlineStyleSingle)};
        } else {
            attrs = @{NSFontAttributeName: baseFont, NSForegroundColorAttributeName: textColor};
        }
        [out appendAttributedString:[[[NSAttributedString alloc] initWithString:stext attributes:attrs] autorelease]];
    }
    return out;
}

#pragma mark - Actions

- (void)cancelTapped { if (self.onDismiss) self.onDismiss(); }
- (void)downloadTapped { if (self.onDownload) self.onDownload(self.version, self.changelog, self.url); }
- (void)cancelDownloadTapped { if (self.onCancelDownload) self.onCancelDownload(); }
- (void)retryTapped { if (self.onRetry) self.onRetry(self.version, self.changelog, self.url); }

@end
