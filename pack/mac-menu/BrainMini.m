#import <AppKit/AppKit.h>
#import <Foundation/Foundation.h>
#import <ApplicationServices/ApplicationServices.h>

static id BrainCleanJSON(id obj) {
    if (obj == nil || obj == [NSNull null]) return nil;
    if ([obj isKindOfClass:[NSDictionary class]]) {
        NSMutableDictionary *out = [NSMutableDictionary dictionary];
        [(NSDictionary *)obj enumerateKeysAndObjectsUsingBlock:^(id key, id value, BOOL *stop) {
            id cleaned = BrainCleanJSON(value);
            if (cleaned) out[key] = cleaned;
        }];
        return out;
    }
    if ([obj isKindOfClass:[NSArray class]]) {
        NSMutableArray *out = [NSMutableArray array];
        for (id value in (NSArray *)obj) {
            id cleaned = BrainCleanJSON(value);
            if (cleaned) [out addObject:cleaned];
        }
        return out;
    }
    return obj;
}

#pragma mark - Helpers

static BOOL BrainAppearanceIsDark(NSAppearance *appearance) {
    NSAppearanceName name = [appearance bestMatchFromAppearancesWithNames:@[NSAppearanceNameAqua, NSAppearanceNameDarkAqua]];
    return [name isEqualToString:NSAppearanceNameDarkAqua];
}

static NSColor *BrainCardFill(void) {
    return [[NSColor controlBackgroundColor] colorWithAlphaComponent:0.72];
}

static NSColor *BrainCardStroke(void) {
    return [[NSColor separatorColor] colorWithAlphaComponent:0.50];
}

static NSColor *BrainAccent(void) {
    return [NSColor controlAccentColor];
}

static NSColor *BrainSelectedTabFill(void) {
    return [NSColor colorWithName:nil dynamicProvider:^NSColor *(NSAppearance *appearance) {
        return BrainAppearanceIsDark(appearance) ? [NSColor colorWithWhite:1.0 alpha:0.15] : [NSColor colorWithWhite:1.0 alpha:0.96];
    }];
}

static NSColor *BrainSelectedTabStroke(void) {
    return [NSColor colorWithName:nil dynamicProvider:^NSColor *(NSAppearance *appearance) {
        return BrainAppearanceIsDark(appearance) ? [NSColor colorWithWhite:1.0 alpha:0.10] : [[NSColor separatorColor] colorWithAlphaComponent:0.45];
    }];
}

static NSImage *BrainSymbol(NSString *name, CGFloat pointSize, NSFontWeight weight) {
    if (!name.length) return nil;
    NSImage *img = [NSImage imageWithSystemSymbolName:name accessibilityDescription:nil];
    if (!img) return nil;
    NSImageSymbolConfiguration *cfg = [NSImageSymbolConfiguration configurationWithPointSize:pointSize weight:weight];
    NSImage *configured = cfg ? [img imageWithSymbolConfiguration:cfg] : img;
    configured.template = YES;
    return configured;
}

static NSImage *BrainBundleImage(NSString *name) {
    NSString *path = [[NSBundle mainBundle] pathForResource:name ofType:@"png"];
    if (!path.length) return nil;
    return [[NSImage alloc] initWithContentsOfFile:path];
}

static NSImage *BrainLogoImage(void) {
    return BrainBundleImage(@"Logo");
}

static NSImage *BrainMenuLogoImage(void) {
    NSImage *img = BrainBundleImage(@"LogoMenuTemplate@2x") ?: BrainBundleImage(@"LogoMenuTemplate");
    if (img) {
        img.template = YES;
        img.size = NSMakeSize(18, 18);
        return img;
    }
    return nil;
}

static NSFont *BrainRoundedFont(CGFloat size, NSFontWeight weight) {
    NSFont *f = [NSFont systemFontOfSize:size weight:weight];
    NSFontDescriptor *desc = [f.fontDescriptor fontDescriptorWithDesign:NSFontDescriptorSystemDesignRounded];
    if (desc) {
        NSFont *rounded = [NSFont fontWithDescriptor:desc size:size];
        if (rounded) return rounded;
    }
    return f;
}

static NSFont *BrainNumberFont(CGFloat size, NSFontWeight weight) {
    NSFont *f = [NSFont monospacedDigitSystemFontOfSize:size weight:weight];
    NSFontDescriptor *desc = [f.fontDescriptor fontDescriptorWithDesign:NSFontDescriptorSystemDesignRounded];
    if (desc) {
        NSFont *rounded = [NSFont fontWithDescriptor:desc size:size];
        if (rounded) return rounded;
    }
    return f;
}

static NSTextField *BrainLabel(NSString *text, NSFont *font, NSColor *color, NSInteger lines) {
    NSTextField *label = [NSTextField labelWithString:text ?: @""];
    label.translatesAutoresizingMaskIntoConstraints = NO;
    label.font = font;
    label.textColor = color;
    label.selectable = NO;
    label.editable = NO;
    label.bordered = NO;
    label.drawsBackground = NO;
    label.maximumNumberOfLines = lines;
    label.lineBreakMode = (lines == 1) ? NSLineBreakByTruncatingTail : NSLineBreakByWordWrapping;
    label.cell.usesSingleLineMode = (lines == 1);
    if (lines != 1) {
        label.cell.wraps = YES;
        label.cell.scrollable = NO;
        label.cell.truncatesLastVisibleLine = (lines > 0);
    }
    label.alignment = NSTextAlignmentNatural;
    [label setContentCompressionResistancePriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationHorizontal];
    [label setContentCompressionResistancePriority:NSLayoutPriorityRequired forOrientation:NSLayoutConstraintOrientationVertical];
    return label;
}

static NSTextField *BrainCaption(NSString *text, NSColor *color) {
    NSDictionary *attrs = @{
        NSFontAttributeName: [NSFont systemFontOfSize:9.5 weight:NSFontWeightSemibold],
        NSForegroundColorAttributeName: color,
        NSKernAttributeName: @0.7
    };
    NSAttributedString *attr = [[NSAttributedString alloc] initWithString:[text uppercaseString] attributes:attrs];
    NSTextField *label = [NSTextField labelWithAttributedString:attr];
    label.translatesAutoresizingMaskIntoConstraints = NO;
    label.selectable = NO;
    label.maximumNumberOfLines = 1;
    label.lineBreakMode = NSLineBreakByTruncatingTail;
    return label;
}

static NSDate *BrainDateFromValue(id value) {
    if ([value isKindOfClass:[NSNumber class]]) {
        return [NSDate dateWithTimeIntervalSince1970:[value doubleValue]];
    }
    if ([value isKindOfClass:[NSString class]]) {
        NSString *s = (NSString *)value;
        if (!s.length) return nil;
        static NSISO8601DateFormatter *frac = nil;
        static NSISO8601DateFormatter *plain = nil;
        static dispatch_once_t onceToken;
        dispatch_once(&onceToken, ^{
            frac = [NSISO8601DateFormatter new];
            frac.formatOptions = NSISO8601DateFormatWithInternetDateTime | NSISO8601DateFormatWithFractionalSeconds;
            plain = [NSISO8601DateFormatter new];
            plain.formatOptions = NSISO8601DateFormatWithInternetDateTime;
        });
        NSDate *d = [frac dateFromString:s] ?: [plain dateFromString:s];
        if (d) return d;
        NSTimeInterval t = s.doubleValue;
        return t > 0 ? [NSDate dateWithTimeIntervalSince1970:t] : nil;
    }
    return nil;
}

static NSString *BrainAgo(NSDate *date) {
    if (!date) return @"sin datos";
    NSTimeInterval delta = -[date timeIntervalSinceNow];
    if (delta < 0) delta = 0;
    if (delta < 5) return @"hace unos segundos";
    if (delta < 60) return [NSString stringWithFormat:@"hace %ld s", (long)llround(delta)];
    if (delta < 3600) return [NSString stringWithFormat:@"hace %ld min", (long)floor(delta / 60.0)];
    if (delta < 86400) return [NSString stringWithFormat:@"hace %ld h", (long)floor(delta / 3600.0)];
    return [NSString stringWithFormat:@"hace %ld d", (long)floor(delta / 86400.0)];
}

static NSString *BrainDuration(NSTimeInterval seconds) {
    if (seconds <= 30) return @"ahora";
    NSInteger totalMinutes = (NSInteger)ceil(seconds / 60.0);
    NSInteger h = totalMinutes / 60;
    NSInteger m = totalMinutes % 60;
    if (h <= 0) return [NSString stringWithFormat:@"%ld min", (long)m];
    if (m == 0) return [NSString stringWithFormat:@"%ld h", (long)h];
    return [NSString stringWithFormat:@"%ld h %ld min", (long)h, (long)m];
}

static NSString *BrainDateLabel(NSDate *date, BOOL relativeToNow) {
    if (!date) return @"—";
    NSCalendar *cal = [[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
    cal.timeZone = [NSTimeZone timeZoneWithName:@"Europe/Madrid"];
    NSDateFormatter *fmt = [NSDateFormatter new];
    fmt.locale = [NSLocale localeWithLocaleIdentifier:@"es_ES"];
    fmt.timeZone = cal.timeZone;
    if (relativeToNow) {
        NSDate *now = [NSDate date];
        if ([cal isDate:date inSameDayAsDate:now]) {
            fmt.dateFormat = @"'Hoy' HH:mm";
            return [fmt stringFromDate:date];
        }
        NSDate *tomorrow = [cal dateByAddingUnit:NSCalendarUnitDay value:1 toDate:now options:0];
        if (tomorrow && [cal isDate:date inSameDayAsDate:tomorrow]) {
            fmt.dateFormat = @"'Mañana' HH:mm";
            return [fmt stringFromDate:date];
        }
    }
    fmt.dateFormat = @"d MMM, HH:mm";
    return [fmt stringFromDate:date];
}

static NSString *BrainClockLabel(NSDate *date) {
    if (!date) return @"";
    NSDateFormatter *fmt = [NSDateFormatter new];
    fmt.locale = [NSLocale localeWithLocaleIdentifier:@"es_ES"];
    fmt.timeZone = [NSTimeZone timeZoneWithName:@"Europe/Madrid"];
    fmt.dateFormat = @"HH:mm";
    return [fmt stringFromDate:date];
}

static NSDate *BrainDateAtTime(NSDate *day, NSInteger hour, NSInteger minute, NSCalendar *cal) {
    NSDateComponents *c = [cal components:NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay fromDate:day];
    c.hour = hour;
    c.minute = minute;
    c.second = 0;
    return [cal dateFromComponents:c];
}

static void BrainAlert(NSString *title, NSString *text) {
    [NSApp activateIgnoringOtherApps:YES];
    NSAlert *a = [NSAlert new];
    a.messageText = title ?: @"";
    a.informativeText = text ?: @"";
    [a addButtonWithTitle:@"Aceptar"];
    [a runModal];
}

#pragma mark - Styled views

@interface BrainBoxView : NSView
@property (nonatomic, strong) NSColor *fillColor;
@property (nonatomic, strong) NSColor *strokeColor;
@property (nonatomic, assign) CGFloat cornerRadius;
@property (nonatomic, assign) CGFloat borderWidth;
- (instancetype)initWithFillColor:(NSColor *)fill strokeColor:(NSColor *)stroke cornerRadius:(CGFloat)radius;
- (void)refreshColors;
@end

@implementation BrainBoxView

- (instancetype)initWithFrame:(NSRect)frameRect {
    return [self initWithFillColor:BrainCardFill() strokeColor:BrainCardStroke() cornerRadius:14];
}

- (instancetype)initWithFillColor:(NSColor *)fill strokeColor:(NSColor *)stroke cornerRadius:(CGFloat)radius {
    self = [super initWithFrame:NSZeroRect];
    if (self) {
        self.translatesAutoresizingMaskIntoConstraints = NO;
        self.wantsLayer = YES;
        self.layer.masksToBounds = YES;
        _fillColor = fill;
        _strokeColor = stroke;
        _cornerRadius = radius;
        _borderWidth = stroke ? 1.0 : 0.0;
        [self refreshColors];
    }
    return self;
}

- (BOOL)wantsUpdateLayer {
    return YES;
}

- (void)updateLayer {
    [super updateLayer];
    [self refreshColors];
}

- (void)refreshColors {
    if (!self.layer) return;
    [self.effectiveAppearance performAsCurrentDrawingAppearance:^{
        self.layer.backgroundColor = (self.fillColor ?: NSColor.clearColor).CGColor;
        self.layer.cornerRadius = self.cornerRadius;
        self.layer.masksToBounds = YES;
        self.layer.borderWidth = self.strokeColor ? self.borderWidth : 0.0;
        self.layer.borderColor = (self.strokeColor ?: NSColor.clearColor).CGColor;
    }];
}

- (void)viewDidMoveToWindow {
    [super viewDidMoveToWindow];
    [self refreshColors];
}

- (void)viewDidChangeEffectiveAppearance {
    [super viewDidChangeEffectiveAppearance];
    [self refreshColors];
}

- (void)setFillColor:(NSColor *)fillColor {
    _fillColor = fillColor;
    [self refreshColors];
}

- (void)setStrokeColor:(NSColor *)strokeColor {
    _strokeColor = strokeColor;
    _borderWidth = strokeColor ? 1.0 : 0.0;
    [self refreshColors];
}

- (void)setCornerRadius:(CGFloat)cornerRadius {
    _cornerRadius = cornerRadius;
    [self refreshColors];
}

@end

@interface BrainBadgeView : BrainBoxView
@property (nonatomic, copy) NSString *badgeText;
@property (nonatomic, strong) NSImageView *iconView;
@property (nonatomic, strong) NSTextField *textLabel;
- (instancetype)initWithText:(NSString *)text symbol:(NSString *)symbol tint:(NSColor *)tint;
@end

@implementation BrainBadgeView

- (instancetype)initWithText:(NSString *)text symbol:(NSString *)symbol tint:(NSColor *)tint {
    self = [super initWithFillColor:[tint colorWithAlphaComponent:0.14] strokeColor:[tint colorWithAlphaComponent:0.30] cornerRadius:7];
    if (self) {
        _badgeText = [text copy] ?: @"";
        NSMutableArray<NSView *> *views = [NSMutableArray array];
        if (symbol.length) {
            NSImage *img = BrainSymbol(symbol, 9, NSFontWeightSemibold);
            if (img) {
                _iconView = [[NSImageView alloc] init];
                _iconView.translatesAutoresizingMaskIntoConstraints = NO;
                _iconView.image = img;
                _iconView.contentTintColor = tint;
                _iconView.imageScaling = NSImageScaleProportionallyDown;
                [_iconView setContentHuggingPriority:NSLayoutPriorityRequired forOrientation:NSLayoutConstraintOrientationHorizontal];
                [views addObject:_iconView];
            }
        }
        _textLabel = BrainLabel(_badgeText, [NSFont systemFontOfSize:10 weight:NSFontWeightSemibold], tint, 1);
        [_textLabel setContentCompressionResistancePriority:NSLayoutPriorityRequired forOrientation:NSLayoutConstraintOrientationHorizontal];
        [views addObject:_textLabel];
        NSStackView *stack = [NSStackView stackViewWithViews:views];
        stack.translatesAutoresizingMaskIntoConstraints = NO;
        stack.orientation = NSUserInterfaceLayoutOrientationHorizontal;
        stack.spacing = 4;
        stack.alignment = NSLayoutAttributeCenterY;
        [self addSubview:stack];
        [NSLayoutConstraint activateConstraints:@[
            [stack.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:7],
            [stack.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-7],
            [stack.topAnchor constraintEqualToAnchor:self.topAnchor constant:3],
            [stack.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-3],
        ]];
        [self setContentHuggingPriority:NSLayoutPriorityRequired forOrientation:NSLayoutConstraintOrientationHorizontal];
        [self setContentCompressionResistancePriority:NSLayoutPriorityRequired forOrientation:NSLayoutConstraintOrientationHorizontal];
    }
    return self;
}

- (NSSize)intrinsicContentSize {
    NSSize ts = [self.badgeText sizeWithAttributes:@{NSFontAttributeName: [NSFont systemFontOfSize:10 weight:NSFontWeightSemibold]}];
    CGFloat width = ceil(ts.width) + 14.0 + (self.iconView ? 18.0 : 0.0);
    return NSMakeSize(MAX(width, 28.0), 20.0);
}

@end

typedef NS_ENUM(NSInteger, BrainPillStyle) {
    BrainPillStylePrimary,
    BrainPillStyleSecondary,
    BrainPillStyleGhost,
    BrainPillStyleDestructive,
    BrainPillStyleOn,
    BrainPillStyleTab,
    BrainPillStyleTabSelected
};

@interface BrainPillButton : NSButton
@property (nonatomic, assign) BrainPillStyle pillStyle;
@property (nonatomic, assign) BOOL compact;
@property (nonatomic, assign) BOOL iconOnly;
@property (nonatomic, assign) CGFloat horizontalPadding;
@property (nonatomic, copy) NSString *pillTitle;
@property (nonatomic, copy) void (^handler)(void);
@property (nonatomic, strong) NSTrackingArea *hoverArea;
@property (nonatomic, assign) BOOL hovered;
+ (instancetype)buttonWithTitle:(NSString *)title symbol:(NSString *)symbol style:(BrainPillStyle)style handler:(void (^)(void))handler;
- (instancetype)initWithTitle:(NSString *)title symbol:(NSString *)symbol style:(BrainPillStyle)style handler:(void (^)(void))handler;
- (void)setSymbolName:(NSString *)symbol;
- (void)updateAppearance;
@end

@implementation BrainPillButton

+ (instancetype)buttonWithTitle:(NSString *)title symbol:(NSString *)symbol style:(BrainPillStyle)style handler:(void (^)(void))handler {
    return [[self alloc] initWithTitle:title symbol:symbol style:style handler:handler];
}

- (instancetype)initWithTitle:(NSString *)title symbol:(NSString *)symbol style:(BrainPillStyle)style handler:(void (^)(void))handler {
    self = [super initWithFrame:NSZeroRect];
    if (self) {
        self.translatesAutoresizingMaskIntoConstraints = NO;
        self.bordered = NO;
        self.bezelStyle = NSBezelStyleRegularSquare;
        self.focusRingType = NSFocusRingTypeNone;
        self.buttonType = NSButtonTypeMomentaryChange;
        self.wantsLayer = YES;
        self.layer.masksToBounds = YES;
        self.imagePosition = NSImageLeading;
        self.imageHugsTitle = YES;
        self.imageScaling = NSImageScaleProportionallyDown;
        self.horizontalPadding = 11.0;
        self.compact = NO;
        self.iconOnly = NO;
        self.pillStyle = style;
        _pillTitle = [title copy] ?: @"";
        self.handler = handler;
        self.target = self;
        self.action = @selector(handleClick);
        [self setSymbolName:symbol];
        [self setContentHuggingPriority:NSLayoutPriorityDefaultHigh forOrientation:NSLayoutConstraintOrientationHorizontal];
        [self setContentCompressionResistancePriority:800 forOrientation:NSLayoutConstraintOrientationHorizontal];
        [self updateAppearance];
    }
    return self;
}

- (void)handleClick {
    if (self.handler) self.handler();
}

- (NSFont *)fontForStyle {
    CGFloat size = self.compact ? 11.0 : 11.5;
    NSFontWeight weight = NSFontWeightMedium;
    if (self.pillStyle == BrainPillStylePrimary || self.pillStyle == BrainPillStyleOn || self.pillStyle == BrainPillStyleTabSelected) {
        weight = NSFontWeightSemibold;
    }
    return [NSFont systemFontOfSize:size weight:weight];
}

- (void)setSymbolName:(NSString *)symbol {
    if (symbol.length) {
        NSImage *img = BrainSymbol(symbol, self.iconOnly ? 13 : 10.5, NSFontWeightMedium);
        self.image = img;
    } else {
        self.image = nil;
    }
    [self invalidateIntrinsicContentSize];
    [self updateAppearance];
}

- (void)setPillTitle:(NSString *)pillTitle {
    _pillTitle = [pillTitle copy] ?: @"";
    self.title = _pillTitle;
    [self invalidateIntrinsicContentSize];
    [self updateAppearance];
}

- (void)setPillStyle:(BrainPillStyle)pillStyle {
    _pillStyle = pillStyle;
    [self invalidateIntrinsicContentSize];
    [self updateAppearance];
}

- (void)setCompact:(BOOL)compact {
    _compact = compact;
    [self invalidateIntrinsicContentSize];
    [self updateAppearance];
}

- (void)setIconOnly:(BOOL)iconOnly {
    _iconOnly = iconOnly;
    [self invalidateIntrinsicContentSize];
    [self updateAppearance];
}

- (void)setEnabled:(BOOL)enabled {
    [super setEnabled:enabled];
    [self updateAppearance];
}

- (void)updateAppearance {
    NSColor *bg = [NSColor clearColor];
    NSColor *fg = [NSColor labelColor];
    NSColor *stroke = nil;
    CGFloat radius = 9.0;
    switch (self.pillStyle) {
        case BrainPillStylePrimary:
            bg = BrainAccent();
            fg = [NSColor whiteColor];
            break;
        case BrainPillStyleSecondary:
            bg = [[NSColor controlBackgroundColor] colorWithAlphaComponent:self.hovered ? 0.98 : 0.72];
            fg = [NSColor labelColor];
            stroke = [[NSColor separatorColor] colorWithAlphaComponent:0.55];
            break;
        case BrainPillStyleGhost:
            bg = self.hovered ? [[NSColor labelColor] colorWithAlphaComponent:0.08] : [NSColor clearColor];
            fg = self.hovered ? [NSColor labelColor] : [NSColor secondaryLabelColor];
            break;
        case BrainPillStyleDestructive:
            bg = [[NSColor systemRedColor] colorWithAlphaComponent:self.hovered ? 0.18 : 0.10];
            fg = [NSColor systemRedColor];
            stroke = [[NSColor systemRedColor] colorWithAlphaComponent:0.28];
            break;
        case BrainPillStyleOn:
            bg = [[NSColor controlAccentColor] colorWithAlphaComponent:0.16];
            fg = [NSColor controlAccentColor];
            stroke = [[NSColor controlAccentColor] colorWithAlphaComponent:0.32];
            break;
        case BrainPillStyleTab:
            bg = self.hovered ? [[NSColor labelColor] colorWithAlphaComponent:0.06] : [NSColor clearColor];
            fg = self.hovered ? [NSColor labelColor] : [NSColor secondaryLabelColor];
            radius = 8.0;
            break;
        case BrainPillStyleTabSelected:
            bg = BrainSelectedTabFill();
            fg = [NSColor labelColor];
            stroke = BrainSelectedTabStroke();
            radius = 8.0;
            break;
    }
    self.alphaValue = self.enabled ? 1.0 : 0.45;
    self.layer.cornerRadius = self.iconOnly ? 15.0 : radius;
    self.layer.masksToBounds = YES;
    [self.effectiveAppearance performAsCurrentDrawingAppearance:^{
        self.layer.backgroundColor = bg.CGColor;
        self.layer.borderWidth = stroke ? 1.0 : 0.0;
        self.layer.borderColor = (stroke ?: NSColor.clearColor).CGColor;
        self.layer.cornerRadius = self.iconOnly ? 15.0 : radius;
    }];
    self.font = [self fontForStyle];
    self.contentTintColor = fg;
    self.title = self.pillTitle;
    [self setNeedsDisplay:YES];
}

- (NSSize)intrinsicContentSize {
    if (self.iconOnly) return NSMakeSize(30.0, 30.0);
    CGFloat height = self.compact ? 26.0 : 28.0;
    if (self.pillStyle == BrainPillStyleTab || self.pillStyle == BrainPillStyleTabSelected) height = 28.0;
    NSFont *font = [self fontForStyle];
    NSSize textSize = [self.pillTitle sizeWithAttributes:@{NSFontAttributeName: font}];
    CGFloat width = ceil(textSize.width) + self.horizontalPadding * 2.0;
    if (self.image) width += 15.0;
    return NSMakeSize(MAX(width, height), height);
}

- (void)viewDidMoveToWindow {
    [super viewDidMoveToWindow];
    [self updateAppearance];
}

- (void)viewDidChangeEffectiveAppearance {
    [super viewDidChangeEffectiveAppearance];
    [self updateAppearance];
}

- (void)updateTrackingAreas {
    [super updateTrackingAreas];
    if (self.hoverArea) {
        [self removeTrackingArea:self.hoverArea];
        self.hoverArea = nil;
    }
    NSTrackingAreaOptions opts = NSTrackingMouseEnteredAndExited | NSTrackingActiveInKeyWindow | NSTrackingInVisibleRect;
    self.hoverArea = [[NSTrackingArea alloc] initWithRect:NSZeroRect options:opts owner:self userInfo:nil];
    [self addTrackingArea:self.hoverArea];
}

- (void)mouseEntered:(NSEvent *)event {
    [super mouseEntered:event];
    self.hovered = YES;
    [self updateAppearance];
}

- (void)mouseExited:(NSEvent *)event {
    [super mouseExited:event];
    self.hovered = NO;
    [self updateAppearance];
}

- (void)resetCursorRects {
    [super resetCursorRects];
    if (self.enabled) {
        [self addCursorRect:self.bounds cursor:[NSCursor pointingHandCursor]];
    }
}

@end

@interface BrainProgressBar : NSView
@property (nonatomic, assign) CGFloat progress;
@property (nonatomic, strong) NSColor *barColor;
@end

@implementation BrainProgressBar

- (instancetype)initWithFrame:(NSRect)frameRect {
    self = [super initWithFrame:frameRect];
    if (self) {
        self.translatesAutoresizingMaskIntoConstraints = NO;
        self.progress = 0.0;
        self.barColor = [NSColor systemBlueColor];
        self.wantsLayer = YES;
    }
    return self;
}

- (void)setProgress:(CGFloat)progress {
    _progress = MAX(0.0, MIN(1.0, progress));
    [self setNeedsDisplay:YES];
}

- (void)setBarColor:(NSColor *)barColor {
    _barColor = barColor;
    [self setNeedsDisplay:YES];
}

- (void)viewDidChangeEffectiveAppearance {
    [super viewDidChangeEffectiveAppearance];
    [self setNeedsDisplay:YES];
}

- (void)drawRect:(NSRect)dirtyRect {
    [super drawRect:dirtyRect];
    CGFloat height = NSHeight(self.bounds);
    if (height <= 0) return;
    CGFloat radius = height / 2.0;
    NSBezierPath *track = [NSBezierPath bezierPathWithRoundedRect:self.bounds xRadius:radius yRadius:radius];
    [[[NSColor labelColor] colorWithAlphaComponent:0.10] setFill];
    [track fill];
    if (self.progress > 0.001) {
        NSRect fillRect = self.bounds;
        CGFloat width = NSWidth(self.bounds) * self.progress;
        width = MIN(NSWidth(self.bounds), MAX(width, height));
        fillRect.size.width = width;
        NSBezierPath *fill = [NSBezierPath bezierPathWithRoundedRect:fillRect xRadius:radius yRadius:radius];
        [(self.barColor ?: [NSColor systemBlueColor]) setFill];
        [fill fill];
    }
}

@end

@interface BrainMetricView : BrainBoxView
@property (nonatomic, strong) NSImageView *iconView;
@property (nonatomic, strong) NSTextField *valueLabel;
@property (nonatomic, strong) NSTextField *detailLabel;
@property (nonatomic, strong) BrainProgressBar *progressBar;
- (instancetype)initWithCaption:(NSString *)caption symbol:(NSString *)symbol hasProgress:(BOOL)hasProgress;
- (void)setValue:(NSString *)value detail:(NSString *)detail color:(NSColor *)color progress:(CGFloat)progress barColor:(NSColor *)barColor;
- (void)setSymbol:(NSString *)symbol;
@end

@implementation BrainMetricView

- (instancetype)initWithCaption:(NSString *)caption symbol:(NSString *)symbol hasProgress:(BOOL)hasProgress {
    self = [super initWithFillColor:BrainCardFill() strokeColor:BrainCardStroke() cornerRadius:14];
    if (self) {
        [self.heightAnchor constraintEqualToConstant:82].active = YES;
        _iconView = [[NSImageView alloc] init];
        _iconView.translatesAutoresizingMaskIntoConstraints = NO;
        _iconView.image = BrainSymbol(symbol, 10.5, NSFontWeightSemibold);
        _iconView.contentTintColor = [NSColor secondaryLabelColor];
        _iconView.imageScaling = NSImageScaleProportionallyDown;
        [_iconView setContentHuggingPriority:NSLayoutPriorityRequired forOrientation:NSLayoutConstraintOrientationHorizontal];

        NSTextField *captionLabel = BrainCaption(caption, [NSColor secondaryLabelColor]);
        NSStackView *captionRow = [NSStackView stackViewWithViews:@[_iconView, captionLabel]];
        captionRow.translatesAutoresizingMaskIntoConstraints = NO;
        captionRow.orientation = NSUserInterfaceLayoutOrientationHorizontal;
        captionRow.spacing = 4;
        captionRow.alignment = NSLayoutAttributeCenterY;

        _valueLabel = BrainLabel(@"—", BrainNumberFont(16, NSFontWeightSemibold), [NSColor labelColor], 1);
        _detailLabel = BrainLabel(@"", [NSFont systemFontOfSize:10.5 weight:NSFontWeightRegular], [NSColor tertiaryLabelColor], 1);
        [_detailLabel setContentCompressionResistancePriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationHorizontal];

        NSMutableArray<NSView *> *items = [NSMutableArray arrayWithObjects:captionRow, _valueLabel, _detailLabel, nil];
        if (hasProgress) {
            _progressBar = [[BrainProgressBar alloc] initWithFrame:NSZeroRect];
            [_progressBar.heightAnchor constraintEqualToConstant:4].active = YES;
            [items addObject:_progressBar];
        }
        NSStackView *content = [NSStackView stackViewWithViews:items];
        content.translatesAutoresizingMaskIntoConstraints = NO;
        content.orientation = NSUserInterfaceLayoutOrientationVertical;
        content.alignment = NSLayoutAttributeLeading;
        content.spacing = 2;
        content.distribution = NSStackViewDistributionFill;
        if (hasProgress) [content setCustomSpacing:3 afterView:_detailLabel];
        [self addSubview:content];
        [NSLayoutConstraint activateConstraints:@[
            [content.topAnchor constraintEqualToAnchor:self.topAnchor constant:10],
            [content.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:11],
            [content.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-11],
            [content.bottomAnchor constraintLessThanOrEqualToAnchor:self.bottomAnchor constant:-8],
        ]];
        if (_progressBar) {
            [_progressBar.widthAnchor constraintEqualToAnchor:content.widthAnchor].active = YES;
        }
    }
    return self;
}

- (void)setValue:(NSString *)value detail:(NSString *)detail color:(NSColor *)color progress:(CGFloat)progress barColor:(NSColor *)barColor {
    self.valueLabel.stringValue = value ?: @"—";
    self.valueLabel.textColor = color ?: [NSColor labelColor];
    self.detailLabel.stringValue = detail ?: @"";
    if (self.progressBar) {
        if (progress >= 0) self.progressBar.progress = progress;
        if (barColor) self.progressBar.barColor = barColor;
    }
}

- (void)setSymbol:(NSString *)symbol {
    NSImage *img = BrainSymbol(symbol, 10.5, NSFontWeightSemibold);
    if (img) self.iconView.image = img;
}

@end

@interface BrainFlippedView : NSView
@end

@implementation BrainFlippedView
- (BOOL)isFlipped { return YES; }
@end

static NSStackView *BrainHRow(NSArray<NSView *> *views, CGFloat spacing) {
    NSStackView *s = [NSStackView stackViewWithViews:views];
    s.translatesAutoresizingMaskIntoConstraints = NO;
    s.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    s.alignment = NSLayoutAttributeCenterY;
    s.spacing = spacing;
    s.distribution = NSStackViewDistributionFill;
    return s;
}

static NSStackView *BrainVRow(NSArray<NSView *> *views, CGFloat spacing, NSLayoutAttribute alignment) {
    NSStackView *s = [NSStackView stackViewWithViews:views];
    s.translatesAutoresizingMaskIntoConstraints = NO;
    s.orientation = NSUserInterfaceLayoutOrientationVertical;
    s.alignment = alignment;
    s.spacing = spacing;
    s.distribution = NSStackViewDistributionFill;
    return s;
}

static NSView *BrainSpacer(void) {
    NSView *v = [[NSView alloc] init];
    v.translatesAutoresizingMaskIntoConstraints = NO;
    [v setContentHuggingPriority:1 forOrientation:NSLayoutConstraintOrientationHorizontal];
    [v setContentCompressionResistancePriority:1 forOrientation:NSLayoutConstraintOrientationHorizontal];
    return v;
}

@interface BrainModeCard : BrainBoxView
@property (nonatomic, copy) void (^handler)(void);
@property (nonatomic, assign) BOOL hovered;
@property (nonatomic, assign) BOOL busy;
@property (nonatomic, strong) NSTrackingArea *trackingArea;
@property (nonatomic, strong) NSTextField *titleLabel;
@property (nonatomic, strong) NSTextField *subtitleLabel;
- (instancetype)initWithTitle:(NSString *)title subtitle:(NSString *)subtitle handler:(void (^)(void))handler;
- (void)setTitleText:(NSString *)title subtitle:(NSString *)subtitle;
@end

@implementation BrainModeCard

- (instancetype)initWithTitle:(NSString *)title subtitle:(NSString *)subtitle handler:(void (^)(void))handler {
    self = [super initWithFillColor:[[NSColor controlAccentColor] colorWithAlphaComponent:0.09]
                       strokeColor:[[NSColor controlAccentColor] colorWithAlphaComponent:0.28]
                      cornerRadius:12];
    if (self) {
        self.handler = handler;
        [self.heightAnchor constraintEqualToConstant:46].active = YES;

        BrainBoxView *iconTile = [[BrainBoxView alloc] initWithFillColor:[[NSColor controlAccentColor] colorWithAlphaComponent:0.16]
                                                            strokeColor:[[NSColor controlAccentColor] colorWithAlphaComponent:0.30]
                                                           cornerRadius:8];
        [iconTile.widthAnchor constraintEqualToConstant:28].active = YES;
        [iconTile.heightAnchor constraintEqualToConstant:28].active = YES;
        NSImageView *icon = [[NSImageView alloc] init];
        icon.translatesAutoresizingMaskIntoConstraints = NO;
        icon.image = BrainSymbol(@"cpu", 13, NSFontWeightSemibold) ?: BrainSymbol(@"sparkles", 13, NSFontWeightSemibold);
        icon.contentTintColor = BrainAccent();
        icon.imageScaling = NSImageScaleProportionallyDown;
        [iconTile addSubview:icon];
        [NSLayoutConstraint activateConstraints:@[
            [icon.centerXAnchor constraintEqualToAnchor:iconTile.centerXAnchor],
            [icon.centerYAnchor constraintEqualToAnchor:iconTile.centerYAnchor],
            [icon.widthAnchor constraintEqualToConstant:15],
            [icon.heightAnchor constraintEqualToConstant:15],
        ]];

        self.titleLabel = BrainLabel(title, [NSFont systemFontOfSize:12.5 weight:NSFontWeightSemibold], [NSColor labelColor], 1);
        self.subtitleLabel = BrainLabel(subtitle, [NSFont systemFontOfSize:9.5 weight:NSFontWeightRegular], [NSColor secondaryLabelColor], 1);
        [self.subtitleLabel setContentCompressionResistancePriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationHorizontal];
        NSStackView *text = BrainVRow(@[self.titleLabel, self.subtitleLabel], 1, NSLayoutAttributeLeading);

        NSImageView *chevron = [[NSImageView alloc] init];
        chevron.translatesAutoresizingMaskIntoConstraints = NO;
        chevron.image = BrainSymbol(@"chevron.right", 10, NSFontWeightSemibold);
        chevron.contentTintColor = [NSColor tertiaryLabelColor];
        chevron.imageScaling = NSImageScaleProportionallyDown;

        NSStackView *row = BrainHRow(@[iconTile, text, BrainSpacer(), chevron], 9);
        [self addSubview:row];
        [NSLayoutConstraint activateConstraints:@[
            [row.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:10],
            [row.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-12],
            [row.topAnchor constraintEqualToAnchor:self.topAnchor constant:8],
            [row.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-8],
            [text.widthAnchor constraintLessThanOrEqualToAnchor:row.widthAnchor constant:-48],
        ]];
        self.busy = NO;
        self.toolTip = @"Prepara el Mac: carga al 70 %, protección térmica de batería a 30 °C y curva de ventiladores por CPU Core (average).";
        self.accessibilityRole = NSAccessibilityButtonRole;
        self.accessibilityLabel = title;
    }
    return self;
}

- (void)setTitleText:(NSString *)title subtitle:(NSString *)subtitle {
    self.titleLabel.stringValue = title ?: @"";
    self.subtitleLabel.stringValue = subtitle ?: @"";
    self.accessibilityLabel = title ?: @"";
}

- (void)setBusy:(BOOL)busy {
    _busy = busy;
    self.alphaValue = busy ? 0.65 : 1.0;
    [self refreshModeColors];
    [self resetCursorRects];
}

- (void)refreshModeColors {
    CGFloat fillAlpha = self.hovered && !self.busy ? 0.15 : 0.09;
    CGFloat strokeAlpha = self.hovered && !self.busy ? 0.42 : 0.28;
    self.fillColor = [[NSColor controlAccentColor] colorWithAlphaComponent:fillAlpha];
    self.strokeColor = [[NSColor controlAccentColor] colorWithAlphaComponent:strokeAlpha];
}

- (void)updateTrackingAreas {
    [super updateTrackingAreas];
    if (self.trackingArea) {
        [self removeTrackingArea:self.trackingArea];
        self.trackingArea = nil;
    }
    NSTrackingAreaOptions opts = NSTrackingMouseEnteredAndExited | NSTrackingActiveInKeyWindow | NSTrackingInVisibleRect;
    self.trackingArea = [[NSTrackingArea alloc] initWithRect:NSZeroRect options:opts owner:self userInfo:nil];
    [self addTrackingArea:self.trackingArea];
}

- (void)mouseEntered:(NSEvent *)event {
    [super mouseEntered:event];
    self.hovered = YES;
    [self refreshModeColors];
}

- (void)mouseExited:(NSEvent *)event {
    [super mouseExited:event];
    self.hovered = NO;
    [self refreshModeColors];
}

- (BOOL)acceptsFirstMouse:(NSEvent *)event {
    return !self.busy;
}

- (NSView *)hitTest:(NSPoint)point {
    NSView *hit = [super hitTest:point];
    return hit ? self : nil;
}

- (void)mouseDown:(NSEvent *)event {
    if (self.busy) return;
    self.alphaValue = 0.8;
}

- (void)mouseUp:(NSEvent *)event {
    if (self.busy) return;
    self.alphaValue = 1.0;
    NSPoint p = [self convertPoint:event.locationInWindow fromView:nil];
    if (NSPointInRect(p, self.bounds) && self.handler) self.handler();
}

- (void)resetCursorRects {
    [super resetCursorRects];
    if (!self.busy) [self addCursorRect:self.bounds cursor:[NSCursor pointingHandCursor]];
}

@end

static BrainBoxView *BrainMakeCard(void) {
    return [[BrainBoxView alloc] initWithFillColor:BrainCardFill() strokeColor:BrainCardStroke() cornerRadius:14];
}

static NSStackView *BrainEmbed(BrainBoxView *card, NSStackView *stack, CGFloat padding) {
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.topAnchor constraintEqualToAnchor:card.topAnchor constant:padding],
        [stack.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:padding],
        [stack.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-padding],
        [stack.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-padding],
    ]];
    return stack;
}

static NSView *BrainEmptyState(NSString *symbol, NSString *title, NSString *subtitle) {
    NSView *container = [[NSView alloc] init];
    container.translatesAutoresizingMaskIntoConstraints = NO;
    [container.heightAnchor constraintEqualToConstant:190].active = YES;

    NSImageView *icon = [[NSImageView alloc] init];
    icon.translatesAutoresizingMaskIntoConstraints = NO;
    icon.image = BrainSymbol(symbol, 26, NSFontWeightRegular);
    icon.contentTintColor = [NSColor tertiaryLabelColor];
    icon.imageScaling = NSImageScaleProportionallyDown;

    NSTextField *t = BrainLabel(title, [NSFont systemFontOfSize:12.5 weight:NSFontWeightSemibold], [NSColor secondaryLabelColor], 1);
    t.alignment = NSTextAlignmentCenter;
    NSTextField *s = BrainLabel(subtitle, [NSFont systemFontOfSize:10.5 weight:NSFontWeightRegular], [NSColor tertiaryLabelColor], 2);
    s.alignment = NSTextAlignmentCenter;
    s.preferredMaxLayoutWidth = 280;

    NSStackView *stack = BrainVRow(@[icon, t, s], 6, NSLayoutAttributeCenterX);
    [container addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.centerXAnchor constraintEqualToAnchor:container.centerXAnchor],
        [stack.centerYAnchor constraintEqualToAnchor:container.centerYAnchor],
        [stack.leadingAnchor constraintGreaterThanOrEqualToAnchor:container.leadingAnchor constant:12],
        [stack.trailingAnchor constraintLessThanOrEqualToAnchor:container.trailingAnchor constant:-12],
    ]];
    return container;
}

#pragma mark - Forward declarations

@class ProposalsViewController, QueueViewController, InProgressViewController;
@class ProposalDetailViewController, NewProposalViewController, JobDetailViewController;
@class BrainMiniViewController;

@protocol BrainMiniDelegate <NSObject>
@optional
- (void)brainMiniDidRequestRefresh:(id)sender;
- (void)brainMini:(id)sender didSelectProposal:(NSDictionary *)proposal;
- (void)brainMini:(id)sender didRequestJobDetail:(NSString *)jobId;
- (void)brainMini:(id)sender didCreateProposal:(NSDictionary *)proposal;
- (void)brainMini:(id)sender didDecideProposal:(NSString *)proposalId decision:(NSString *)decision;
- (void)brainMini:(id)sender didSendReply:(NSString *)proposalId reply:(NSString *)reply;
- (void)brainMiniDidRequestAttachPlan:(id)sender completion:(void (^)(NSString *path))completion;
- (void)brainMini:(id)sender didPreviewPlan:(NSString *)path;
@end

@interface BrainMini : NSObject <NSApplicationDelegate, BrainMiniDelegate>
@property (nonatomic, strong) NSStatusItem *statusItem;
@property (nonatomic, strong) NSPopover *popover;
@property (nonatomic, strong) BrainMiniViewController *popoverContent;
@property (nonatomic, strong) NSDictionary *snapshot;
@property (nonatomic, strong) NSDate *refreshed;
@property (nonatomic, assign) BOOL busy;
@property (nonatomic, assign) BOOL failed;
@property (nonatomic, strong) NSTask *dashboard;
@property (nonatomic, strong) NSTimer *timer;
@property (nonatomic, strong) NSString *runtimePath;
@property (nonatomic, strong) NSString *pythonPath;
@property (nonatomic, strong) NSDictionary *environment;
- (void)run:(NSString *)script args:(NSArray *)args input:(NSData *)input completion:(void (^)(NSData *, BOOL))done;
- (void)refresh;
- (void)refreshAction:(id)sender;
- (void)toggleAuto:(id)sender;
- (void)openPanel:(id)sender;
- (void)quit:(id)sender;
- (BOOL)alert:(NSString *)title text:(NSString *)text confirm:(NSString *)confirm;
@end

#pragma mark - List controllers

@interface BrainListViewController : NSViewController
@property (nonatomic, strong) NSScrollView *scrollView;
@property (nonatomic, strong) NSStackView *stackView;
- (void)displayCards:(NSArray<NSView *> *)cards emptySymbol:(NSString *)symbol emptyTitle:(NSString *)title emptySubtitle:(NSString *)subtitle;
@end

@implementation BrainListViewController

- (void)loadView {
    self.view = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 388, 280)];
    self.view.wantsLayer = YES;

    self.scrollView = [[NSScrollView alloc] initWithFrame:self.view.bounds];
    self.scrollView.translatesAutoresizingMaskIntoConstraints = NO;
    self.scrollView.drawsBackground = NO;
    self.scrollView.hasVerticalScroller = YES;
    self.scrollView.hasHorizontalScroller = NO;
    self.scrollView.autohidesScrollers = YES;
    self.scrollView.scrollerStyle = NSScrollerStyleOverlay;
    self.scrollView.borderType = NSNoBorder;
    [self.view addSubview:self.scrollView];
    [NSLayoutConstraint activateConstraints:@[
        [self.scrollView.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [self.scrollView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.scrollView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.scrollView.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
    ]];

    BrainFlippedView *doc = [[BrainFlippedView alloc] initWithFrame:NSMakeRect(0, 0, 388, 300)];
    doc.translatesAutoresizingMaskIntoConstraints = NO;
    self.stackView = BrainVRow(@[], 8, NSLayoutAttributeLeading);
    self.stackView.detachesHiddenViews = NO;
    [doc addSubview:self.stackView];
    [NSLayoutConstraint activateConstraints:@[
        [self.stackView.topAnchor constraintEqualToAnchor:doc.topAnchor constant:2],
        [self.stackView.leadingAnchor constraintEqualToAnchor:doc.leadingAnchor constant:2],
        [self.stackView.trailingAnchor constraintEqualToAnchor:doc.trailingAnchor constant:-2],
        [self.stackView.bottomAnchor constraintEqualToAnchor:doc.bottomAnchor constant:-6],
    ]];
    [self.scrollView setDocumentView:doc];
    [NSLayoutConstraint activateConstraints:@[
        [doc.leadingAnchor constraintEqualToAnchor:self.scrollView.contentView.leadingAnchor],
        [doc.topAnchor constraintEqualToAnchor:self.scrollView.contentView.topAnchor],
        [doc.widthAnchor constraintEqualToAnchor:self.scrollView.contentView.widthAnchor],
    ]];
}

- (void)displayCards:(NSArray<NSView *> *)cards emptySymbol:(NSString *)symbol emptyTitle:(NSString *)title emptySubtitle:(NSString *)subtitle {
    NSClipView *clipView = self.scrollView.contentView;
    CGFloat savedY = clipView.bounds.origin.y;
    for (NSView *sub in [self.stackView.arrangedSubviews copy]) {
        [self.stackView removeArrangedSubview:sub];
        [sub removeFromSuperview];
    }
    if (cards.count == 0) {
        NSView *empty = BrainEmptyState(symbol, title, subtitle);
        [self.stackView addArrangedSubview:empty];
        [empty.widthAnchor constraintEqualToAnchor:self.stackView.widthAnchor].active = YES;
    } else {
        for (NSView *card in cards) {
            [self.stackView addArrangedSubview:card];
            [card.widthAnchor constraintEqualToAnchor:self.stackView.widthAnchor].active = YES;
        }
    }
    [self.stackView layoutSubtreeIfNeeded];
    NSView *doc = self.scrollView.documentView;
    if (doc && clipView) {
        CGFloat maxY = MAX(0.0, NSHeight(doc.frame) - NSHeight(clipView.bounds));
        CGFloat y = MIN(MAX(0.0, savedY), maxY);
        [clipView scrollToPoint:NSMakePoint(0, y)];
        [self.scrollView reflectScrolledClipView:clipView];
    }
}

@end

@interface ProposalsViewController : BrainListViewController
@property (nonatomic, weak) id delegate;
- (void)updateWithSnapshot:(NSDictionary *)snapshot;
@end

@implementation ProposalsViewController

- (NSView *)cardForProposal:(NSDictionary *)p {
    NSString *project = [p[@"project"] isKindOfClass:NSString.class] ? p[@"project"] : @"—";
    NSString *objective = [p[@"objective"] isKindOfClass:NSString.class] ? p[@"objective"] : ([p[@"id"] isKindOfClass:NSString.class] ? p[@"id"] : @"—");
    NSString *jobId = [p[@"id"] isKindOfClass:NSString.class] ? p[@"id"] : @"";
    NSInteger priority = [p[@"priority"] integerValue];
    NSDictionary *route = [p[@"route"] isKindOfClass:NSDictionary.class] ? p[@"route"] : @{};
    NSString *routeMode = [route[@"mode"] isKindOfClass:NSString.class] ? route[@"mode"] : @"—";
    NSString *routeModel = [route[@"model"] isKindOfClass:NSString.class] ? route[@"model"] : nil;
    NSDate *created = BrainDateFromValue(p[@"created_at"]);
    NSColor *prioColor = priority >= 75 ? [NSColor systemOrangeColor] : [NSColor systemBlueColor];

    BrainBoxView *card = BrainMakeCard();
    NSStackView *v = BrainVRow(@[], 8, NSLayoutAttributeLeading);

    BrainBadgeView *projectBadge = [[BrainBadgeView alloc] initWithText:project symbol:@"folder.fill" tint:[NSColor systemBlueColor]];
    BrainBadgeView *prioBadge = [[BrainBadgeView alloc] initWithText:[NSString stringWithFormat:@"Prioridad %ld", (long)priority] symbol:@"flag.fill" tint:prioColor];
    NSTextField *idLabel = BrainLabel(jobId, [NSFont monospacedSystemFontOfSize:9.5 weight:NSFontWeightMedium], [NSColor tertiaryLabelColor], 1);
    idLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;
    NSStackView *badgeRow = BrainHRow(@[projectBadge, prioBadge, BrainSpacer(), idLabel], 6);
    [v addArrangedSubview:badgeRow];

    NSTextField *objectiveLabel = BrainLabel(objective, [NSFont systemFontOfSize:13 weight:NSFontWeightSemibold], [NSColor labelColor], 2);
    objectiveLabel.preferredMaxLayoutWidth = 364;
    [v addArrangedSubview:objectiveLabel];

    NSString *routeDesc = routeModel.length ? [NSString stringWithFormat:@"%@ · %@", routeMode, routeModel] : routeMode;
    NSTextField *meta = BrainLabel([NSString stringWithFormat:@"Ruta: %@ · Creada %@", routeDesc, BrainAgo(created)], [NSFont systemFontOfSize:10 weight:NSFontWeightRegular], [NSColor tertiaryLabelColor], 1);
    [v addArrangedSubview:meta];

    __weak typeof(self) weakSelf = self;
    BrainPillButton *detail = [BrainPillButton buttonWithTitle:@"Detalle" symbol:@"doc.text" style:BrainPillStyleSecondary handler:^{
        id<BrainMiniDelegate> d = weakSelf.delegate;
        if ([d respondsToSelector:@selector(brainMini:didSelectProposal:)]) [d brainMini:weakSelf didSelectProposal:p];
    }];
    detail.compact = YES;

    BrainPillButton *nowBtn = [BrainPillButton buttonWithTitle:@"Ahora" symbol:nil style:BrainPillStylePrimary handler:^{
        id<BrainMiniDelegate> d = weakSelf.delegate;
        if ([d respondsToSelector:@selector(brainMini:didDecideProposal:decision:)]) [d brainMini:weakSelf didDecideProposal:jobId decision:@"now"];
    }];
    nowBtn.compact = YES;

    BrainPillButton *queueBtn = [BrainPillButton buttonWithTitle:@"Cola" symbol:nil style:BrainPillStyleSecondary handler:^{
        id<BrainMiniDelegate> d = weakSelf.delegate;
        if ([d respondsToSelector:@selector(brainMini:didDecideProposal:decision:)]) [d brainMini:weakSelf didDecideProposal:jobId decision:@"queue"];
    }];
    queueBtn.compact = YES;

    BrainPillButton *nightBtn = [BrainPillButton buttonWithTitle:@"Noche" symbol:nil style:BrainPillStyleSecondary handler:^{
        id<BrainMiniDelegate> d = weakSelf.delegate;
        if ([d respondsToSelector:@selector(brainMini:didDecideProposal:decision:)]) [d brainMini:weakSelf didDecideProposal:jobId decision:@"night"];
    }];
    nightBtn.compact = YES;

    BrainPillButton *declineBtn = [BrainPillButton buttonWithTitle:@"Descartar" symbol:nil style:BrainPillStyleDestructive handler:^{
        id<BrainMiniDelegate> d = weakSelf.delegate;
        if ([d respondsToSelector:@selector(brainMini:didDecideProposal:decision:)]) [d brainMini:weakSelf didDecideProposal:jobId decision:@"decline"];
    }];
    declineBtn.compact = YES;

    NSStackView *actions = BrainHRow(@[detail, BrainSpacer(), nowBtn, queueBtn, nightBtn, declineBtn], 6);
    [v addArrangedSubview:actions];

    [NSLayoutConstraint activateConstraints:@[
        [badgeRow.widthAnchor constraintEqualToAnchor:v.widthAnchor],
        [objectiveLabel.widthAnchor constraintEqualToAnchor:v.widthAnchor],
        [meta.widthAnchor constraintEqualToAnchor:v.widthAnchor],
        [actions.widthAnchor constraintEqualToAnchor:v.widthAnchor],
    ]];
    BrainEmbed(card, v, 12);
    return card;
}

- (void)updateWithSnapshot:(NSDictionary *)snapshot {
    NSArray *jobs = [snapshot[@"jobs"] isKindOfClass:NSArray.class] ? snapshot[@"jobs"] : @[];
    NSMutableArray<NSView *> *cards = [NSMutableArray array];
    for (NSDictionary *j in jobs) {
        if ([j isKindOfClass:NSDictionary.class] && [j[@"status"] isEqualToString:@"proposed"]) {
            [cards addObject:[self cardForProposal:j]];
        }
    }
    [self displayCards:cards emptySymbol:@"tray" emptyTitle:@"Sin propuestas pendientes" emptySubtitle:@"Cuando llegue una nueva propuesta aparecerá aquí."];
}

@end

@interface QueueViewController : BrainListViewController
@property (nonatomic, weak) id delegate;
- (void)updateWithSnapshot:(NSDictionary *)snapshot;
@end

@implementation QueueViewController

- (NSView *)cardForJob:(NSDictionary *)j {
    NSString *project = [j[@"project"] isKindOfClass:NSString.class] ? j[@"project"] : @"—";
    NSString *objective = [j[@"objective"] isKindOfClass:NSString.class] ? j[@"objective"] : ([j[@"id"] isKindOfClass:NSString.class] ? j[@"id"] : @"—");
    NSString *jobId = [j[@"id"] isKindOfClass:NSString.class] ? j[@"id"] : @"";
    NSString *status = [j[@"status"] isKindOfClass:NSString.class] ? j[@"status"] : @"";
    BOOL isScheduled = [status isEqualToString:@"scheduled"];
    BOOL nightOnly = [j[@"night_only"] boolValue];
    NSDate *nextRun = BrainDateFromValue(j[@"next_run"]);
    NSInteger priority = [j[@"priority"] integerValue];
    NSInteger attempts = [j[@"attempts"] integerValue];

    BrainBoxView *card = BrainMakeCard();
    NSStackView *v = BrainVRow(@[], 8, NSLayoutAttributeLeading);

    BrainBadgeView *projectBadge = [[BrainBadgeView alloc] initWithText:project symbol:@"folder.fill" tint:[NSColor systemBlueColor]];
    BrainBadgeView *statusBadge = [[BrainBadgeView alloc] initWithText:(isScheduled ? @"Programada" : @"En cola") symbol:(isScheduled ? @"calendar" : @"clock.fill") tint:(isScheduled ? [NSColor systemIndigoColor] : [NSColor systemTealColor])];
    NSMutableArray<NSView *> *badges = [NSMutableArray arrayWithObjects:projectBadge, statusBadge, nil];
    if (nightOnly) {
        [badges addObject:[[BrainBadgeView alloc] initWithText:@"Solo noche" symbol:@"moon.stars.fill" tint:[NSColor systemPurpleColor]]];
    }
    [badges addObject:BrainSpacer()];
    NSStackView *badgeRow = BrainHRow(badges, 6);
    [v addArrangedSubview:badgeRow];

    NSTextField *objectiveLabel = BrainLabel(objective, [NSFont systemFontOfSize:13 weight:NSFontWeightSemibold], [NSColor labelColor], 2);
    objectiveLabel.preferredMaxLayoutWidth = 364;
    [v addArrangedSubview:objectiveLabel];

    NSString *nextLabel = nextRun ? BrainDateLabel(nextRun, YES) : @"—";
    NSString *metaText = [NSString stringWithFormat:@"Próxima: %@ · Prioridad %ld · Intento %ld", nextLabel, (long)priority, (long)attempts];
    NSTextField *meta = BrainLabel(metaText, [NSFont systemFontOfSize:10 weight:NSFontWeightRegular], [NSColor tertiaryLabelColor], 1);
    [v addArrangedSubview:meta];

    __weak typeof(self) weakSelf = self;
    BrainPillButton *detail = [BrainPillButton buttonWithTitle:@"Detalle" symbol:@"doc.text" style:BrainPillStyleSecondary handler:^{
        id<BrainMiniDelegate> d = weakSelf.delegate;
        if ([d respondsToSelector:@selector(brainMini:didRequestJobDetail:)]) [d brainMini:weakSelf didRequestJobDetail:jobId];
    }];
    detail.compact = YES;
    NSStackView *actions = BrainHRow(@[BrainSpacer(), detail], 6);
    [v addArrangedSubview:actions];

    [NSLayoutConstraint activateConstraints:@[
        [badgeRow.widthAnchor constraintEqualToAnchor:v.widthAnchor],
        [objectiveLabel.widthAnchor constraintEqualToAnchor:v.widthAnchor],
        [meta.widthAnchor constraintEqualToAnchor:v.widthAnchor],
        [actions.widthAnchor constraintEqualToAnchor:v.widthAnchor],
    ]];
    BrainEmbed(card, v, 12);
    return card;
}

- (void)updateWithSnapshot:(NSDictionary *)snapshot {
    NSArray *jobs = [snapshot[@"jobs"] isKindOfClass:NSArray.class] ? snapshot[@"jobs"] : @[];
    NSMutableArray<NSView *> *cards = [NSMutableArray array];
    for (NSDictionary *j in jobs) {
        if ([j isKindOfClass:NSDictionary.class] && ([j[@"status"] isEqualToString:@"queued"] || [j[@"status"] isEqualToString:@"scheduled"])) {
            [cards addObject:[self cardForJob:j]];
        }
    }
    [self displayCards:cards emptySymbol:@"tray" emptyTitle:@"La cola está vacía" emptySubtitle:@"Las tareas aprobadas para cola o noche aparecerán aquí."];
}

@end

@interface InProgressViewController : BrainListViewController
@property (nonatomic, weak) id delegate;
@property (nonatomic, assign) BOOL queuePaused;
- (void)updateWithSnapshot:(NSDictionary *)snapshot;
@end

@implementation InProgressViewController

- (void)statusStyleForStatus:(NSString *)status title:(NSString **)titleOut symbol:(NSString **)symbolOut color:(NSColor **)colorOut {
    if ([status isEqualToString:@"running"]) {
        *titleOut = @"Ejecutando"; *symbolOut = @"bolt.fill"; *colorOut = [NSColor systemBlueColor];
    } else if ([status isEqualToString:@"interrupted"]) {
        *titleOut = @"Interrumpida"; *symbolOut = @"exclamationmark.triangle.fill"; *colorOut = [NSColor systemOrangeColor];
    } else if ([status isEqualToString:@"awaiting_review"]) {
        *titleOut = @"En revisión"; *symbolOut = @"checkmark.seal.fill"; *colorOut = [NSColor systemPurpleColor];
    } else if ([status isEqualToString:@"awaiting_agent"]) {
        *titleOut = @"Requiere agente"; *symbolOut = @"person.crop.circle.fill"; *colorOut = [NSColor systemTealColor];
    } else {
        *titleOut = status.length ? status : @"—"; *symbolOut = @"circle.fill"; *colorOut = [NSColor secondaryLabelColor];
    }
}

- (NSView *)cardForJob:(NSDictionary *)j {
    NSString *project = [j[@"project"] isKindOfClass:NSString.class] ? j[@"project"] : @"—";
    NSString *objective = [j[@"objective"] isKindOfClass:NSString.class] ? j[@"objective"] : ([j[@"id"] isKindOfClass:NSString.class] ? j[@"id"] : @"—");
    NSString *jobId = [j[@"id"] isKindOfClass:NSString.class] ? j[@"id"] : @"";
    NSString *status = [j[@"status"] isKindOfClass:NSString.class] ? j[@"status"] : @"";
    NSDictionary *route = [j[@"route"] isKindOfClass:NSDictionary.class] ? j[@"route"] : @{};
    NSString *mode = [route[@"mode"] isKindOfClass:NSString.class] ? route[@"mode"] : @"—";
    NSString *model = [route[@"model"] isKindOfClass:NSString.class] ? route[@"model"] : nil;
    NSString *routeDesc = model.length ? [NSString stringWithFormat:@"%@ · %@", mode, model] : mode;
    NSInteger attempts = [j[@"attempts"] integerValue];
    NSDate *updated = BrainDateFromValue(j[@"updated_at"]);

    NSString *statusTitle = nil; NSString *statusSymbol = nil; NSColor *statusColor = nil;
    [self statusStyleForStatus:status title:&statusTitle symbol:&statusSymbol color:&statusColor];

    BrainBoxView *card = BrainMakeCard();
    NSStackView *v = BrainVRow(@[], 8, NSLayoutAttributeLeading);

    BrainBadgeView *projectBadge = [[BrainBadgeView alloc] initWithText:project symbol:@"folder.fill" tint:[NSColor systemBlueColor]];
    BrainBadgeView *statusBadge = [[BrainBadgeView alloc] initWithText:statusTitle symbol:statusSymbol tint:statusColor];
    NSMutableArray<NSView *> *badges = [NSMutableArray arrayWithObjects:projectBadge, statusBadge, nil];
    if ([j[@"night_only"] boolValue]) {
        [badges addObject:[[BrainBadgeView alloc] initWithText:@"Solo noche" symbol:@"moon.stars.fill" tint:[NSColor systemPurpleColor]]];
    }
    [badges addObject:BrainSpacer()];
    NSStackView *badgeRow = BrainHRow(badges, 6);
    [v addArrangedSubview:badgeRow];

    NSTextField *objectiveLabel = BrainLabel(objective, [NSFont systemFontOfSize:13 weight:NSFontWeightSemibold], [NSColor labelColor], 2);
    objectiveLabel.preferredMaxLayoutWidth = 364;
    [v addArrangedSubview:objectiveLabel];

    NSMutableArray<NSString *> *metaParts = [NSMutableArray array];
    [metaParts addObject:[NSString stringWithFormat:@"Ruta: %@", routeDesc]];
    [metaParts addObject:[NSString stringWithFormat:@"Intento %ld", (long)attempts]];
    if (updated) [metaParts addObject:[NSString stringWithFormat:@"Actualizado %@", BrainAgo(updated)]];
    NSTextField *meta = BrainLabel([metaParts componentsJoinedByString:@" · "], [NSFont systemFontOfSize:10 weight:NSFontWeightRegular], [NSColor tertiaryLabelColor], 1);
    [v addArrangedSubview:meta];

    __weak typeof(self) weakSelf = self;
    BOOL isRunning = [status isEqualToString:@"running"];
    BOOL isPausedLike = [status isEqualToString:@"paused"] || (isRunning && self.queuePaused);
    BrainPillButton *pauseResume = nil;
    if ([status isEqualToString:@"interrupted"]) {
        pauseResume = [BrainPillButton buttonWithTitle:@"Reintentar" symbol:@"arrow.clockwise" style:BrainPillStylePrimary handler:^{
            BrainMini *app = (BrainMini *)NSApp.delegate;
            if ([app alert:@"Reintentar tarea interrumpida" text:[NSString stringWithFormat:@"Tarea: %@. Confirma que el worker anterior está detenido para reintentarla.", jobId] confirm:@"Reintentar"]) {
                [app run:@"client.py" args:@[@"review", jobId, @"retry", @"--evidence", @"Confirmación explícita de Pablo desde Brain Mini (reintento)", @"--confirmed-stopped"] input:nil completion:^(NSData *d, BOOL ok) {
                    BrainAlert(ok ? @"Reintento encolado" : @"No se pudo reintentar", ok ? @"La tarea vuelve a la cola para el worker." : @"Comprueba la conexión y el estado de la tarea.");
                    [app refreshAction:nil];
                }];
            }
        }];
    } else if (isRunning || [status isEqualToString:@"paused"]) {
        if (isPausedLike) {
            pauseResume = [BrainPillButton buttonWithTitle:@"Reanudar" symbol:@"play.fill" style:BrainPillStylePrimary handler:^{
                BrainMini *app = (BrainMini *)NSApp.delegate;
                [app run:@"client.py" args:@[@"resume", jobId] input:nil completion:^(NSData *d, BOOL ok) {
                    BrainAlert(ok ? @"Trabajo reanudado" : @"No se pudo reanudar", ok ? @"La cola vuelve a aceptar trabajos según prioridad." : @"Comprueba la conexión con Gen10.");
                    [app refreshAction:nil];
                }];
            }];
        } else {
            pauseResume = [BrainPillButton buttonWithTitle:@"Pausar" symbol:@"pause.fill" style:BrainPillStyleSecondary handler:^{
                BrainMini *app = (BrainMini *)NSApp.delegate;
                [app run:@"client.py" args:@[@"pause", jobId, @"--reason", @"Pausa solicitada desde Brain Mini"] input:nil completion:^(NSData *d, BOOL ok) {
                    BrainAlert(ok ? @"Pausa solicitada" : @"No se pudo solicitar la pausa", ok ? @"No se lanzarán nuevos trabajos hasta reanudar. La etapa en curso termina de forma cooperativa." : @"Comprueba la conexión con Gen10 y el estado de la cola.");
                    [app refreshAction:nil];
                }];
            }];
        }
        pauseResume.compact = YES;
    }

    BrainPillButton *acceptResult = nil;
    BrainPillButton *rejectResult = nil;
    if ([status isEqualToString:@"awaiting_review"]) {
        acceptResult = [BrainPillButton buttonWithTitle:@"Aceptar" symbol:@"checkmark.circle.fill" style:BrainPillStylePrimary handler:^{
            BrainMini *app = (BrainMini *)NSApp.delegate;
            if ([app alert:@"Aceptar resultado" text:[NSString stringWithFormat:@"Tarea: %@. Confirma que el resultado es correcto y puede darse por hecho.", jobId] confirm:@"Aceptar"]) {
                [app run:@"client.py" args:@[@"review", jobId, @"accept", @"--evidence", @"Confirmación explícita de Pablo desde Brain Mini"] input:nil completion:^(NSData *d, BOOL ok) {
                    BrainAlert(ok ? @"Resultado aceptado" : @"No se pudo aceptar", ok ? @"La tarea queda marcada como hecha." : @"Comprueba la conexión y el estado de la tarea.");
                    [app refreshAction:nil];
                }];
            }
        }];
        acceptResult.compact = YES;
        rejectResult = [BrainPillButton buttonWithTitle:@"Rechazar" symbol:@"xmark.circle" style:BrainPillStyleDestructive handler:^{
            BrainMini *app = (BrainMini *)NSApp.delegate;
            if ([app alert:@"Rechazar resultado" text:[NSString stringWithFormat:@"Tarea: %@. Confirma que rechazas el resultado.", jobId] confirm:@"Rechazar"]) {
                [app run:@"client.py" args:@[@"review", jobId, @"reject", @"--evidence", @"Rechazo explícito de Pablo desde Brain Mini"] input:nil completion:^(NSData *d, BOOL ok) {
                    BrainAlert(ok ? @"Resultado rechazado" : @"No se pudo rechazar", ok ? @"La tarea queda marcada como rechazada." : @"Comprueba la conexión y el estado de la tarea.");
                    [app refreshAction:nil];
                }];
            }
        }];
        rejectResult.compact = YES;
    }

    BrainPillButton *detail = [BrainPillButton buttonWithTitle:@"Detalle" symbol:@"doc.text" style:BrainPillStyleSecondary handler:^{
        id<BrainMiniDelegate> d = weakSelf.delegate;
        if ([d respondsToSelector:@selector(brainMini:didRequestJobDetail:)]) [d brainMini:weakSelf didRequestJobDetail:jobId];
    }];
    detail.compact = YES;

    BrainPillButton *github = [BrainPillButton buttonWithTitle:@"GitHub" symbol:@"arrow.up.right.square" style:BrainPillStyleGhost handler:^{
        NSString *encodedProject = [project stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLPathAllowedCharacterSet]] ?: project;
        NSString *encodedId = [jobId stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLPathAllowedCharacterSet]] ?: jobId;
        NSString *urlString = [NSString stringWithFormat:@"https://github.com/DaybyDay-csv/OpenCode-Brain/tree/main/brain/%@/tasks/%@", encodedProject, encodedId];
        NSURL *url = [NSURL URLWithString:urlString];
        if (url) [[NSWorkspace sharedWorkspace] openURL:url];
    }];
    github.compact = YES;

    NSMutableArray<NSView *> *actionViews = [NSMutableArray array];
    if (pauseResume) [actionViews addObject:pauseResume];
    if (acceptResult) [actionViews addObject:acceptResult];
    if (rejectResult) [actionViews addObject:rejectResult];
    [actionViews addObject:BrainSpacer()];
    [actionViews addObject:detail];
    [actionViews addObject:github];
    NSStackView *actions = BrainHRow(actionViews, 6);
    [v addArrangedSubview:actions];

    [NSLayoutConstraint activateConstraints:@[
        [badgeRow.widthAnchor constraintEqualToAnchor:v.widthAnchor],
        [objectiveLabel.widthAnchor constraintEqualToAnchor:v.widthAnchor],
        [meta.widthAnchor constraintEqualToAnchor:v.widthAnchor],
        [actions.widthAnchor constraintEqualToAnchor:v.widthAnchor],
    ]];
    BrainEmbed(card, v, 12);
    return card;
}

- (void)updateWithSnapshot:(NSDictionary *)snapshot {
    self.queuePaused = snapshot[@"paused"] ? [snapshot[@"paused"] boolValue] : NO;
    NSArray *jobs = [snapshot[@"jobs"] isKindOfClass:NSArray.class] ? snapshot[@"jobs"] : @[];
    NSMutableArray<NSView *> *cards = [NSMutableArray array];
    for (NSDictionary *j in jobs) {
        if ([j isKindOfClass:NSDictionary.class] && [@[@"running", @"interrupted", @"awaiting_review", @"awaiting_agent"] containsObject:j[@"status"]]) {
            [cards addObject:[self cardForJob:j]];
        }
    }
    [self displayCards:cards emptySymbol:@"bolt.slash" emptyTitle:@"Nada en ejecución" emptySubtitle:@"Cuando el worker empiece una tarea aparecerá aquí con sus controles."];
}

@end

#pragma mark - Proposal detail

@interface ProposalDetailViewController : NSViewController <NSTextViewDelegate>
@property (nonatomic, strong) NSDictionary *proposal;
@property (nonatomic, strong) NSTextView *detailTextView;
@property (nonatomic, strong) NSScrollView *conversationScroll;
@property (nonatomic, strong) NSStackView *conversationStack;
@property (nonatomic, strong) NSTextField *replyField;
@property (nonatomic, strong) BrainPillButton *sendReplyButton;
@property (nonatomic, strong) BrainPillButton *decideNowButton;
@property (nonatomic, strong) BrainPillButton *decideQueueButton;
@property (nonatomic, strong) BrainPillButton *decideNightButton;
@property (nonatomic, strong) BrainPillButton *decideChatButton;
@property (nonatomic, strong) BrainPillButton *decideDeclineButton;
@property (nonatomic, strong) BrainPillButton *closeButton;
@property (nonatomic, strong) NSMutableArray *messages;
@property (nonatomic, weak) id delegate;
@end

@implementation ProposalDetailViewController

- (void)loadView {
    self.title = @"Propuesta";
    self.view = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 480, 620)];
    self.messages = [NSMutableArray array];

    NSDictionary *p = [self.proposal isKindOfClass:NSDictionary.class] ? self.proposal : @{};
    NSStackView *main = BrainVRow(@[], 8, NSLayoutAttributeLeading);
    [self.view addSubview:main];
    [NSLayoutConstraint activateConstraints:@[
        [main.topAnchor constraintEqualToAnchor:self.view.topAnchor constant:16],
        [main.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:16],
        [main.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-16],
        [main.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor constant:-14],
    ]];

    NSString *project = [p[@"project"] isKindOfClass:NSString.class] ? p[@"project"] : @"—";
    NSInteger priority = [p[@"priority"] integerValue];
    NSString *jobId = [p[@"id"] isKindOfClass:NSString.class] ? p[@"id"] : @"";
    BrainBadgeView *projectBadge = [[BrainBadgeView alloc] initWithText:project symbol:@"folder.fill" tint:[NSColor systemBlueColor]];
    BrainBadgeView *prioBadge = [[BrainBadgeView alloc] initWithText:[NSString stringWithFormat:@"Prioridad %ld", (long)priority] symbol:@"flag.fill" tint:(priority >= 75 ? [NSColor systemOrangeColor] : [NSColor systemBlueColor])];
    NSTextField *idLabel = BrainLabel(jobId, [NSFont monospacedSystemFontOfSize:9.5 weight:NSFontWeightMedium], [NSColor tertiaryLabelColor], 1);
    idLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;
    NSStackView *badgeRow = BrainHRow(@[projectBadge, prioBadge, BrainSpacer(), idLabel], 6);
    [main addArrangedSubview:badgeRow];

    NSString *objective = [p[@"objective"] isKindOfClass:NSString.class] ? p[@"objective"] : @"Propuesta";
    NSTextField *objectiveLabel = BrainLabel(objective, BrainRoundedFont(15, NSFontWeightSemibold), [NSColor labelColor], 3);
    objectiveLabel.preferredMaxLayoutWidth = 448;
    [main addArrangedSubview:objectiveLabel];

    [main addArrangedSubview:BrainCaption(@"Detalle", [NSColor secondaryLabelColor])];
    BrainBoxView *detailCard = [[BrainBoxView alloc] initWithFillColor:[[NSColor labelColor] colorWithAlphaComponent:0.045] strokeColor:[[NSColor separatorColor] colorWithAlphaComponent:0.35] cornerRadius:10];
    [detailCard.heightAnchor constraintEqualToConstant:150].active = YES;
    NSScrollView *detailScroll = [[NSScrollView alloc] initWithFrame:NSZeroRect];
    detailScroll.translatesAutoresizingMaskIntoConstraints = NO;
    detailScroll.hasVerticalScroller = YES;
    detailScroll.autohidesScrollers = YES;
    detailScroll.drawsBackground = NO;
    detailScroll.borderType = NSNoBorder;
    self.detailTextView = [[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, 440, 150)];
    self.detailTextView.autoresizingMask = NSViewWidthSizable;
    self.detailTextView.editable = NO;
    self.detailTextView.selectable = YES;
    self.detailTextView.richText = NO;
    self.detailTextView.font = [NSFont monospacedSystemFontOfSize:10.5 weight:NSFontWeightRegular];
    self.detailTextView.textColor = [NSColor secondaryLabelColor];
    self.detailTextView.backgroundColor = [NSColor clearColor];
    self.detailTextView.drawsBackground = NO;
    self.detailTextView.textContainerInset = NSMakeSize(10, 10);
    self.detailTextView.horizontallyResizable = NO;
    self.detailTextView.textContainer.widthTracksTextView = YES;
    [detailScroll setDocumentView:self.detailTextView];
    [detailCard addSubview:detailScroll];
    [NSLayoutConstraint activateConstraints:@[
        [detailScroll.topAnchor constraintEqualToAnchor:detailCard.topAnchor],
        [detailScroll.leadingAnchor constraintEqualToAnchor:detailCard.leadingAnchor],
        [detailScroll.trailingAnchor constraintEqualToAnchor:detailCard.trailingAnchor],
        [detailScroll.bottomAnchor constraintEqualToAnchor:detailCard.bottomAnchor],
    ]];
    [main addArrangedSubview:detailCard];

    [main addArrangedSubview:BrainCaption(@"Conversación", [NSColor secondaryLabelColor])];
    self.conversationScroll = [[NSScrollView alloc] initWithFrame:NSZeroRect];
    self.conversationScroll.translatesAutoresizingMaskIntoConstraints = NO;
    self.conversationScroll.hasVerticalScroller = YES;
    self.conversationScroll.autohidesScrollers = YES;
    self.conversationScroll.hasHorizontalScroller = NO;
    self.conversationScroll.drawsBackground = NO;
    self.conversationScroll.borderType = NSNoBorder;
    BrainFlippedView *doc = [[BrainFlippedView alloc] initWithFrame:NSMakeRect(0, 0, 440, 180)];
    doc.translatesAutoresizingMaskIntoConstraints = NO;
    self.conversationStack = BrainVRow(@[], 6, NSLayoutAttributeLeading);
    [doc addSubview:self.conversationStack];
    [NSLayoutConstraint activateConstraints:@[
        [self.conversationStack.topAnchor constraintEqualToAnchor:doc.topAnchor constant:2],
        [self.conversationStack.leadingAnchor constraintEqualToAnchor:doc.leadingAnchor constant:2],
        [self.conversationStack.trailingAnchor constraintEqualToAnchor:doc.trailingAnchor constant:-2],
        [self.conversationStack.bottomAnchor constraintEqualToAnchor:doc.bottomAnchor constant:-4],
    ]];
    [self.conversationScroll setDocumentView:doc];
    [NSLayoutConstraint activateConstraints:@[
        [doc.leadingAnchor constraintEqualToAnchor:self.conversationScroll.contentView.leadingAnchor],
        [doc.topAnchor constraintEqualToAnchor:self.conversationScroll.contentView.topAnchor],
        [doc.widthAnchor constraintEqualToAnchor:self.conversationScroll.contentView.widthAnchor],
        [self.conversationScroll.heightAnchor constraintGreaterThanOrEqualToConstant:110],
    ]];
    [self.conversationScroll setContentHuggingPriority:1 forOrientation:NSLayoutConstraintOrientationVertical];
    [self.conversationScroll setContentCompressionResistancePriority:1 forOrientation:NSLayoutConstraintOrientationVertical];
    [main addArrangedSubview:self.conversationScroll];

    self.replyField = [[NSTextField alloc] initWithFrame:NSZeroRect];
    self.replyField.translatesAutoresizingMaskIntoConstraints = NO;
    self.replyField.placeholderString = @"Escribe una respuesta…";
    self.replyField.font = [NSFont systemFontOfSize:12];
    self.replyField.target = self;
    self.replyField.action = @selector(sendReply:);
    [self.replyField setContentHuggingPriority:1 forOrientation:NSLayoutConstraintOrientationHorizontal];
    __weak typeof(self) weakSelf = self;
    self.sendReplyButton = [BrainPillButton buttonWithTitle:@"Enviar" symbol:@"paperplane.fill" style:BrainPillStylePrimary handler:^{
        [weakSelf sendReply:nil];
    }];
    self.sendReplyButton.compact = YES;
    NSStackView *replyRow = BrainHRow(@[self.replyField, self.sendReplyButton], 6);
    [main addArrangedSubview:replyRow];

    self.decideNowButton = [BrainPillButton buttonWithTitle:@"Ahora" symbol:@"bolt.fill" style:BrainPillStylePrimary handler:^{ [weakSelf decide:@"now"]; }];
    self.decideQueueButton = [BrainPillButton buttonWithTitle:@"Cola" symbol:nil style:BrainPillStyleSecondary handler:^{ [weakSelf decide:@"queue"]; }];
    self.decideNightButton = [BrainPillButton buttonWithTitle:@"Noche" symbol:@"moon.stars.fill" style:BrainPillStyleSecondary handler:^{ [weakSelf decide:@"night"]; }];
    self.decideChatButton = [BrainPillButton buttonWithTitle:@"Chat" symbol:nil style:BrainPillStyleSecondary handler:^{ [weakSelf decide:@"chat"]; }];
    self.decideDeclineButton = [BrainPillButton buttonWithTitle:@"Descartar" symbol:nil style:BrainPillStyleDestructive handler:^{ [weakSelf decide:@"decline"]; }];
    self.closeButton = [BrainPillButton buttonWithTitle:@"Cerrar" symbol:nil style:BrainPillStyleGhost handler:^{ [weakSelf closeClicked:nil]; }];
    for (BrainPillButton *b in @[self.decideNowButton, self.decideQueueButton, self.decideNightButton, self.decideChatButton, self.decideDeclineButton, self.closeButton]) {
        b.compact = YES;
    }
    NSStackView *buttonsRow = BrainHRow(@[self.decideNowButton, self.decideQueueButton, self.decideNightButton, self.decideChatButton, self.decideDeclineButton, BrainSpacer(), self.closeButton], 6);
    [main addArrangedSubview:buttonsRow];

    [NSLayoutConstraint activateConstraints:@[
        [badgeRow.widthAnchor constraintEqualToAnchor:main.widthAnchor],
        [objectiveLabel.widthAnchor constraintEqualToAnchor:main.widthAnchor],
        [detailCard.widthAnchor constraintEqualToAnchor:main.widthAnchor],
        [self.conversationScroll.widthAnchor constraintEqualToAnchor:main.widthAnchor],
        [replyRow.widthAnchor constraintEqualToAnchor:main.widthAnchor],
        [buttonsRow.widthAnchor constraintEqualToAnchor:main.widthAnchor],
    ]];
}

- (void)setProposal:(NSDictionary *)proposal {
    _proposal = proposal;
    if (self.isViewLoaded) {
        [self updateDetail];
        [self loadConversation];
    }
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [self updateDetail];
    [self loadConversation];
}

- (void)updateDetail {
    NSError *err = nil;
    NSData *data = [NSJSONSerialization dataWithJSONObject:self.proposal ?: @{} options:NSJSONWritingPrettyPrinted | NSJSONWritingSortedKeys error:&err];
    self.detailTextView.string = data ? ([[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: @"—") : @"—";
}

- (void)loadConversation {
    if (!self.proposal || ![self.proposal[@"id"] isKindOfClass:NSString.class]) {
        self.messages = [NSMutableArray array];
        [self rebuildConversation];
        return;
    }
    NSString *proposalId = self.proposal[@"id"];
    BrainMini *app = (BrainMini *)NSApp.delegate;
    __weak typeof(self) weakSelf = self;
    [app run:@"client.py" args:@[@"chat_history", proposalId] input:nil completion:^(NSData *d, BOOL ok) {
        NSMutableArray *loaded = [NSMutableArray array];
        if (ok && d) {
            id obj = [NSJSONSerialization JSONObjectWithData:d options:0 error:nil];
            if ([obj isKindOfClass:NSDictionary.class] && [obj[@"messages"] isKindOfClass:NSArray.class]) {
                [loaded addObjectsFromArray:obj[@"messages"]];
            }
        }
        weakSelf.messages = loaded;
        [weakSelf rebuildConversation];
    }];
}

- (NSView *)rowForMessage:(NSDictionary *)m {
    BOOL human = [[m[@"from"] description] isEqualToString:@"human"];
    NSString *text = [m[@"message"] isKindOfClass:NSString.class] ? m[@"message"] : ([m[@"text"] isKindOfClass:NSString.class] ? m[@"text"] : @"");
    NSDate *at = BrainDateFromValue(m[@"at"]);
    NSColor *accent = BrainAccent();
    NSColor *tint = human ? accent : [NSColor secondaryLabelColor];

    BrainBoxView *bubble = [[BrainBoxView alloc] initWithFillColor:(human ? [accent colorWithAlphaComponent:0.16] : [[NSColor labelColor] colorWithAlphaComponent:0.06]) strokeColor:(human ? [accent colorWithAlphaComponent:0.28] : [[NSColor separatorColor] colorWithAlphaComponent:0.40]) cornerRadius:11];
    NSTextField *who = BrainLabel(human ? @"Tú" : @"Agente", [NSFont systemFontOfSize:9 weight:NSFontWeightSemibold], tint, 1);
    NSTextField *time = BrainLabel(at ? BrainClockLabel(at) : @"", [NSFont systemFontOfSize:9 weight:NSFontWeightRegular], [NSColor tertiaryLabelColor], 1);
    NSStackView *head = BrainHRow(@[who, BrainSpacer(), time], 4);
    NSTextField *body = BrainLabel(text, [NSFont systemFontOfSize:11.5 weight:NSFontWeightRegular], [NSColor labelColor], 0);
    body.preferredMaxLayoutWidth = 310;
    NSStackView *v = BrainVRow(@[head, body], 2, NSLayoutAttributeLeading);
    [bubble addSubview:v];
    [NSLayoutConstraint activateConstraints:@[
        [v.topAnchor constraintEqualToAnchor:bubble.topAnchor constant:6],
        [v.leadingAnchor constraintEqualToAnchor:bubble.leadingAnchor constant:9],
        [v.trailingAnchor constraintEqualToAnchor:bubble.trailingAnchor constant:-9],
        [v.bottomAnchor constraintEqualToAnchor:bubble.bottomAnchor constant:-7],
        [head.widthAnchor constraintEqualToAnchor:v.widthAnchor],
        [body.widthAnchor constraintEqualToAnchor:v.widthAnchor],
    ]];

    NSView *row = [[NSView alloc] init];
    row.translatesAutoresizingMaskIntoConstraints = NO;
    [row addSubview:bubble];
    NSLayoutConstraint *maxWidth = [bubble.widthAnchor constraintLessThanOrEqualToAnchor:row.widthAnchor multiplier:0.84];
    [NSLayoutConstraint activateConstraints:@[
        maxWidth,
        [bubble.topAnchor constraintEqualToAnchor:row.topAnchor constant:1],
        [bubble.bottomAnchor constraintEqualToAnchor:row.bottomAnchor constant:-1],
    ]];
    if (human) {
        [bubble.trailingAnchor constraintEqualToAnchor:row.trailingAnchor].active = YES;
    } else {
        [bubble.leadingAnchor constraintEqualToAnchor:row.leadingAnchor].active = YES;
    }
    return row;
}

- (void)rebuildConversation {
    for (NSView *sub in [self.conversationStack.arrangedSubviews copy]) {
        [self.conversationStack removeArrangedSubview:sub];
        [sub removeFromSuperview];
    }
    if (self.messages.count == 0) {
        NSView *holder = [[NSView alloc] init];
        holder.translatesAutoresizingMaskIntoConstraints = NO;
        [holder.heightAnchor constraintEqualToConstant:130].active = YES;
        NSTextField *empty = BrainLabel(@"Sin mensajes todavía.", [NSFont systemFontOfSize:11 weight:NSFontWeightRegular], [NSColor tertiaryLabelColor], 1);
        empty.alignment = NSTextAlignmentCenter;
        [holder addSubview:empty];
        [NSLayoutConstraint activateConstraints:@[
            [empty.centerXAnchor constraintEqualToAnchor:holder.centerXAnchor],
            [empty.centerYAnchor constraintEqualToAnchor:holder.centerYAnchor],
        ]];
        [self.conversationStack addArrangedSubview:holder];
        [holder.widthAnchor constraintEqualToAnchor:self.conversationStack.widthAnchor].active = YES;
    } else {
        for (NSDictionary *m in self.messages) {
            if (![m isKindOfClass:NSDictionary.class]) continue;
            NSView *row = [self rowForMessage:m];
            [self.conversationStack addArrangedSubview:row];
            [row.widthAnchor constraintEqualToAnchor:self.conversationStack.widthAnchor].active = YES;
        }
    }
    [self.conversationStack layoutSubtreeIfNeeded];
    NSView *doc = self.conversationScroll.documentView;
    if (doc && self.messages.count > 0) {
        NSClipView *clip = self.conversationScroll.contentView;
        CGFloat maxY = MAX(0.0, NSHeight(doc.frame) - NSHeight(clip.bounds));
        [clip scrollToPoint:NSMakePoint(0, maxY)];
        [self.conversationScroll reflectScrolledClipView:clip];
    }
}

- (void)sendReply:(id)sender {
    NSString *reply = [self.replyField.stringValue stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSString *proposalId = self.proposal[@"id"];
    if (!reply.length || ![proposalId isKindOfClass:NSString.class]) return;
    NSString *evidence = [NSString stringWithFormat:@"Respuesta del usuario en Brain Mini: %@", reply];
    self.sendReplyButton.enabled = NO;
    BrainMini *app = (BrainMini *)NSApp.delegate;
    __weak typeof(self) weakSelf = self;
    [app run:@"client.py" args:@[@"chat", proposalId, reply, @"--evidence", evidence] input:nil completion:^(NSData *d, BOOL ok) {
        weakSelf.sendReplyButton.enabled = YES;
        if (ok) {
            weakSelf.replyField.stringValue = @"";
            [weakSelf loadConversation];
        } else {
            BrainAlert(@"No se pudo enviar", @"Comprueba la conexión con Gen10.");
        }
    }];
}

- (void)decideNow:(id)sender { [self decide:@"now"]; }
- (void)decideQueue:(id)sender { [self decide:@"queue"]; }
- (void)decideNight:(id)sender { [self decide:@"night"]; }
- (void)decideChat:(id)sender { [self decide:@"chat"]; }
- (void)decideDecline:(id)sender { [self decide:@"decline"]; }
- (void)closeClicked:(id)sender { [self dismissController:self]; }

- (void)decide:(NSString *)decision {
    id delegate = self.delegate;
    NSString *proposalId = self.proposal[@"id"];
    [self dismissController:self];
    if ([delegate respondsToSelector:@selector(brainMini:didDecideProposal:decision:)]) {
        [delegate brainMini:self didDecideProposal:proposalId decision:decision];
    }
}

@end

#pragma mark - New proposal

@interface NewProposalViewController : NSViewController <NSTextViewDelegate>
@property (nonatomic, strong) NSTextField *titleField;
@property (nonatomic, strong) NSComboBox *projectCombo;
@property (nonatomic, strong) NSTextView *promptTextView;
@property (nonatomic, strong) NSScrollView *promptScroll;
@property (nonatomic, strong) NSTextField *promptPlaceholder;
@property (nonatomic, strong) NSTextField *acceptanceField;
@property (nonatomic, strong) NSPopUpButton *priorityPopup;
@property (nonatomic, strong) NSPopUpButton *destinationPopup;
@property (nonatomic, strong) BrainPillButton *attachPlanButton;
@property (nonatomic, strong) BrainPillButton *previewPlanButton;
@property (nonatomic, strong) BrainPillButton *submitButton;
@property (nonatomic, strong) BrainPillButton *cancelButton;
@property (nonatomic, strong) NSTextField *planNameLabel;
@property (nonatomic, strong) NSTextField *errorLabel;
@property (nonatomic, copy) NSString *attachedPlanPath;
@property (nonatomic, weak) id delegate;
@end

@implementation NewProposalViewController

static NSStackView *BrainFormField(NSString *labelText, NSView *control) {
    NSTextField *label = BrainLabel(labelText, [NSFont systemFontOfSize:10.5 weight:NSFontWeightSemibold], [NSColor secondaryLabelColor], 1);
    NSStackView *v = BrainVRow(@[label, control], 4, NSLayoutAttributeLeading);
    [control.widthAnchor constraintEqualToAnchor:v.widthAnchor].active = YES;
    return v;
}

- (void)loadView {
    self.title = @"Nueva propuesta";
    self.view = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 480, 560)];
    self.view.wantsLayer = YES;

    NSStackView *form = BrainVRow(@[], 12, NSLayoutAttributeLeading);
    [self.view addSubview:form];
    [NSLayoutConstraint activateConstraints:@[
        [form.topAnchor constraintEqualToAnchor:self.view.topAnchor constant:18],
        [form.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:18],
        [form.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-18],
    ]];

    NSTextField *header = BrainLabel(@"Nueva propuesta", BrainRoundedFont(17, NSFontWeightBold), [NSColor labelColor], 1);
    NSTextField *subtitle = BrainLabel(@"Se registra como pendiente; elige destino: solo registrar, ahora, cola, noche o chat.", [NSFont systemFontOfSize:11 weight:NSFontWeightRegular], [NSColor secondaryLabelColor], 2);
    subtitle.preferredMaxLayoutWidth = 444;
    NSStackView *headerStack = BrainVRow(@[header, subtitle], 2, NSLayoutAttributeLeading);
    [form addArrangedSubview:headerStack];

    self.titleField = [[NSTextField alloc] initWithFrame:NSZeroRect];
    self.titleField.translatesAutoresizingMaskIntoConstraints = NO;
    self.titleField.placeholderString = @"Título breve de la propuesta";
    self.titleField.font = [NSFont systemFontOfSize:12];
    self.titleField.bezelStyle = NSTextFieldRoundedBezel;
    [form addArrangedSubview:BrainFormField(@"Título", self.titleField)];

    self.projectCombo = [[NSComboBox alloc] initWithFrame:NSZeroRect];
    self.projectCombo.translatesAutoresizingMaskIntoConstraints = NO;
    self.projectCombo.font = [NSFont systemFontOfSize:12];
    self.projectCombo.completes = YES;
    self.projectCombo.numberOfVisibleItems = 7;
    self.projectCombo.placeholderString = @"Selecciona o escribe un proyecto";
    [self.projectCombo addItemsWithObjectValues:@[@"Brain Router", @"OpenCode Brain", @"ContentFuel", @"Ferra", @"Reformateo Sandisk", @"DaybyDay", @"Nabil", @"Cartri", @"Intermex"]];
    [form addArrangedSubview:BrainFormField(@"Proyecto", self.projectCombo)];

    BrainBoxView *promptCard = [[BrainBoxView alloc] initWithFillColor:[[NSColor labelColor] colorWithAlphaComponent:0.04] strokeColor:[[NSColor separatorColor] colorWithAlphaComponent:0.40] cornerRadius:10];
    [promptCard.heightAnchor constraintEqualToConstant:96].active = YES;
    self.promptScroll = [[NSScrollView alloc] initWithFrame:NSZeroRect];
    self.promptScroll.translatesAutoresizingMaskIntoConstraints = NO;
    self.promptScroll.hasVerticalScroller = YES;
    self.promptScroll.autohidesScrollers = YES;
    self.promptScroll.drawsBackground = NO;
    self.promptScroll.borderType = NSNoBorder;
    self.promptTextView = [[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, 430, 96)];
    self.promptTextView.autoresizingMask = NSViewWidthSizable;
    self.promptTextView.font = [NSFont systemFontOfSize:12];
    self.promptTextView.richText = NO;
    self.promptTextView.drawsBackground = NO;
    self.promptTextView.backgroundColor = [NSColor clearColor];
    self.promptTextView.textColor = [NSColor labelColor];
    self.promptTextView.textContainerInset = NSMakeSize(8, 8);
    self.promptTextView.horizontallyResizable = NO;
    self.promptTextView.textContainer.widthTracksTextView = YES;
    self.promptTextView.delegate = self;
    [self.promptScroll setDocumentView:self.promptTextView];
    [promptCard addSubview:self.promptScroll];
    self.promptPlaceholder = BrainLabel(@"Describe qué debe hacer la tarea…", [NSFont systemFontOfSize:12 weight:NSFontWeightRegular], [NSColor placeholderTextColor], 1);
    [promptCard addSubview:self.promptPlaceholder];
    [NSLayoutConstraint activateConstraints:@[
        [self.promptScroll.topAnchor constraintEqualToAnchor:promptCard.topAnchor],
        [self.promptScroll.leadingAnchor constraintEqualToAnchor:promptCard.leadingAnchor],
        [self.promptScroll.trailingAnchor constraintEqualToAnchor:promptCard.trailingAnchor],
        [self.promptScroll.bottomAnchor constraintEqualToAnchor:promptCard.bottomAnchor],
        [self.promptPlaceholder.topAnchor constraintEqualToAnchor:promptCard.topAnchor constant:9],
        [self.promptPlaceholder.leadingAnchor constraintEqualToAnchor:promptCard.leadingAnchor constant:13],
        [self.promptPlaceholder.trailingAnchor constraintLessThanOrEqualToAnchor:promptCard.trailingAnchor constant:-13],
    ]];
    [form addArrangedSubview:BrainFormField(@"Objetivo", promptCard)];

    self.acceptanceField = [[NSTextField alloc] initWithFrame:NSZeroRect];
    self.acceptanceField.translatesAutoresizingMaskIntoConstraints = NO;
    self.acceptanceField.placeholderString = @"Criterio verificable de aceptación";
    self.acceptanceField.font = [NSFont systemFontOfSize:12];
    self.acceptanceField.bezelStyle = NSTextFieldRoundedBezel;
    [form addArrangedSubview:BrainFormField(@"Criterio de aceptación", self.acceptanceField)];

    self.priorityPopup = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    self.priorityPopup.translatesAutoresizingMaskIntoConstraints = NO;
    [self.priorityPopup addItemsWithTitles:@[@"25", @"50", @"75", @"100"]];
    [self.priorityPopup selectItemAtIndex:1];
    NSStackView *prioField = BrainFormField(@"Prioridad", self.priorityPopup);

    self.destinationPopup = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    self.destinationPopup.translatesAutoresizingMaskIntoConstraints = NO;
    [self.destinationPopup addItemsWithTitles:@[@"Solo registrar (pendiente)", @"Ahora", @"Cola", @"Esta noche (02:00)", @"Chat", @"Descartar"]];
    NSStackView *destField = BrainFormField(@"Destino", self.destinationPopup);

    NSStackView *popupRow = BrainHRow(@[prioField, destField], 10);
    [prioField.widthAnchor constraintEqualToAnchor:destField.widthAnchor].active = YES;
    [form addArrangedSubview:popupRow];

    self.attachPlanButton = [BrainPillButton buttonWithTitle:@"Adjuntar plan .md" symbol:@"paperclip" style:BrainPillStyleSecondary handler:^{
        [self attachPlan:nil];
    }];
    self.attachPlanButton.compact = YES;
    self.planNameLabel = BrainLabel(@"Sin plan adjunto (opcional)", [NSFont systemFontOfSize:10.5 weight:NSFontWeightRegular], [NSColor tertiaryLabelColor], 1);
    self.planNameLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;
    [self.planNameLabel setContentHuggingPriority:1 forOrientation:NSLayoutConstraintOrientationHorizontal];
    self.previewPlanButton = [BrainPillButton buttonWithTitle:@"Ver" symbol:@"eye" style:BrainPillStyleGhost handler:^{
        [self previewPlan:nil];
    }];
    self.previewPlanButton.compact = YES;
    self.previewPlanButton.enabled = NO;
    NSStackView *planRow = BrainHRow(@[self.attachPlanButton, self.planNameLabel, self.previewPlanButton], 8);
    [form addArrangedSubview:planRow];

    self.errorLabel = BrainLabel(@"", [NSFont systemFontOfSize:11 weight:NSFontWeightMedium], [NSColor systemRedColor], 2);
    self.errorLabel.preferredMaxLayoutWidth = 444;
    self.errorLabel.hidden = YES;
    [form addArrangedSubview:self.errorLabel];

    NSArray<NSView *> *formItems = form.arrangedSubviews;
    for (NSView *item in formItems) {
        [item.widthAnchor constraintEqualToAnchor:form.widthAnchor].active = YES;
    }

    self.cancelButton = [BrainPillButton buttonWithTitle:@"Cancelar" symbol:nil style:BrainPillStyleSecondary handler:^{
        [self cancel:nil];
    }];
    self.submitButton = [BrainPillButton buttonWithTitle:@"Enviar propuesta" symbol:@"paperplane.fill" style:BrainPillStylePrimary handler:^{
        [self submit:nil];
    }];
    NSStackView *footer = BrainHRow(@[self.cancelButton, BrainSpacer(), self.submitButton], 8);
    [self.view addSubview:footer];
    [NSLayoutConstraint activateConstraints:@[
        [footer.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:18],
        [footer.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-18],
        [footer.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor constant:-16],
        [form.bottomAnchor constraintLessThanOrEqualToAnchor:footer.topAnchor constant:-12],
    ]];
}

- (void)textDidChange:(NSNotification *)notification {
    self.promptPlaceholder.hidden = self.promptTextView.string.length > 0;
}

- (void)attachPlan:(id)sender {
    if ([self.delegate respondsToSelector:@selector(brainMiniDidRequestAttachPlan:completion:)]) {
        __weak typeof(self) weakSelf = self;
        [self.delegate brainMiniDidRequestAttachPlan:self completion:^(NSString *path) {
            if (!path.length) return;
            weakSelf.attachedPlanPath = path;
            weakSelf.previewPlanButton.enabled = YES;
            NSDictionary *attrs = [[NSFileManager defaultManager] attributesOfItemAtPath:path error:nil];
            unsigned long long bytes = [attrs[NSFileSize] unsignedLongLongValue];
            weakSelf.planNameLabel.stringValue = [NSString stringWithFormat:@"%@ · %.1f KB", [path lastPathComponent], bytes / 1024.0];
        }];
    }
}

- (void)previewPlan:(id)sender {
    if (self.attachedPlanPath && [self.delegate respondsToSelector:@selector(brainMini:didPreviewPlan:)]) {
        [self.delegate brainMini:self didPreviewPlan:self.attachedPlanPath];
    }
}

- (void)cancel:(id)sender {
    [self dismissController:self];
}

- (void)showError:(NSString *)message {
    self.errorLabel.stringValue = message ?: @"";
    self.errorLabel.hidden = (message.length == 0);
}

- (void)submit:(id)sender {
    NSCharacterSet *ws = [NSCharacterSet whitespaceAndNewlineCharacterSet];
    NSString *title = [self.titleField.stringValue stringByTrimmingCharactersInSet:ws];
    NSString *project = [self.projectCombo.stringValue stringByTrimmingCharactersInSet:ws];
    NSString *prompt = [self.promptTextView.string stringByTrimmingCharactersInSet:ws];
    NSString *acceptance = [self.acceptanceField.stringValue stringByTrimmingCharactersInSet:ws];
    if (!title.length || !project.length || !prompt.length || !acceptance.length) {
        [self showError:@"Completa título, proyecto, objetivo y criterio de aceptación."];
        NSBeep();
        return;
    }
    if (title.length > 200) {
        [self showError:@"El título no puede superar 200 caracteres."];
        NSBeep();
        return;
    }
    NSString *priority = self.priorityPopup.titleOfSelectedItem ?: @"50";
    NSString *destination = self.destinationPopup.titleOfSelectedItem ?: @"";
    if ([destination isEqualToString:@"Descartar"]) {
        [self dismissController:self];
        return;
    }

    NSMutableDictionary *proposal = [@{
        @"title": title,
        @"project": project,
        @"objective": prompt,
        @"acceptance": @[acceptance],
        @"priority": @([priority integerValue]),
        @"destination": destination,
        @"plan_path": self.attachedPlanPath ?: @"",
        @"category": @"summary",
        @"risk": @"low",
        @"complexity": @"low"
    } mutableCopy];

    if (self.attachedPlanPath.length > 0) {
        NSData *data = [NSData dataWithContentsOfFile:self.attachedPlanPath];
        if (!data || data.length == 0 || data.length > 32000) {
            BrainAlert(@"Plan no válido", @"El plan debe ser un Markdown legible de hasta 32 KB.");
            return;
        }
        NSString *content = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
        if (!content) {
            BrainAlert(@"Plan no válido", @"El plan debe estar en UTF-8.");
            return;
        }
        proposal[@"plan"] = @{@"filename": [self.attachedPlanPath lastPathComponent], @"content": content, @"version": @1};
    }

    [self showError:nil];
    if ([self.delegate respondsToSelector:@selector(brainMini:didCreateProposal:)]) {
        [self.delegate brainMini:self didCreateProposal:proposal];
    }
    [self dismissController:self];
}

@end

#pragma mark - Job detail

@interface JobDetailViewController : NSViewController
@property (nonatomic, copy) NSString *jobId;
@property (nonatomic, strong) NSTextView *textView;
@property (nonatomic, strong) NSTextField *statusLabel;
@end

@implementation JobDetailViewController

- (void)loadView {
    self.title = @"Detalle del trabajo";
    self.view = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 480, 520)];
    self.view.wantsLayer = YES;

    NSTextField *title = BrainLabel(@"Detalle del trabajo", BrainRoundedFont(16, NSFontWeightBold), [NSColor labelColor], 1);
    self.statusLabel = BrainLabel(self.jobId ?: @"", [NSFont monospacedSystemFontOfSize:10.5 weight:NSFontWeightMedium], [NSColor secondaryLabelColor], 1);
    NSStackView *header = BrainVRow(@[title, self.statusLabel], 2, NSLayoutAttributeLeading);

    BrainBoxView *card = [[BrainBoxView alloc] initWithFillColor:[[NSColor labelColor] colorWithAlphaComponent:0.045] strokeColor:[[NSColor separatorColor] colorWithAlphaComponent:0.35] cornerRadius:10];
    NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:NSZeroRect];
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    scroll.hasVerticalScroller = YES;
    scroll.autohidesScrollers = YES;
    scroll.drawsBackground = NO;
    scroll.borderType = NSNoBorder;
    self.textView = [[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, 440, 400)];
    self.textView.autoresizingMask = NSViewWidthSizable;
    self.textView.editable = NO;
    self.textView.selectable = YES;
    self.textView.richText = NO;
    self.textView.font = [NSFont monospacedSystemFontOfSize:10.5 weight:NSFontWeightRegular];
    self.textView.textColor = [NSColor secondaryLabelColor];
    self.textView.backgroundColor = [NSColor clearColor];
    self.textView.drawsBackground = NO;
    self.textView.textContainerInset = NSMakeSize(10, 10);
    self.textView.horizontallyResizable = NO;
    self.textView.textContainer.widthTracksTextView = YES;
    self.textView.string = @"Cargando…";
    [scroll setDocumentView:self.textView];
    [card addSubview:scroll];
    [NSLayoutConstraint activateConstraints:@[
        [scroll.topAnchor constraintEqualToAnchor:card.topAnchor],
        [scroll.leadingAnchor constraintEqualToAnchor:card.leadingAnchor],
        [scroll.trailingAnchor constraintEqualToAnchor:card.trailingAnchor],
        [scroll.bottomAnchor constraintEqualToAnchor:card.bottomAnchor],
    ]];

    BrainPillButton *close = [BrainPillButton buttonWithTitle:@"Cerrar" symbol:nil style:BrainPillStyleSecondary handler:^{
        [self dismissController:self];
    }];
    NSStackView *footer = BrainHRow(@[BrainSpacer(), close], 8);

    NSStackView *main = BrainVRow(@[header, card, footer], 10, NSLayoutAttributeLeading);
    [self.view addSubview:main];
    [NSLayoutConstraint activateConstraints:@[
        [main.topAnchor constraintEqualToAnchor:self.view.topAnchor constant:16],
        [main.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:16],
        [main.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-16],
        [main.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor constant:-14],
        [header.widthAnchor constraintEqualToAnchor:main.widthAnchor],
        [card.widthAnchor constraintEqualToAnchor:main.widthAnchor],
        [footer.widthAnchor constraintEqualToAnchor:main.widthAnchor],
    ]];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    if (!self.jobId.length) {
        self.textView.string = @"Sin identificador de trabajo.";
        return;
    }
    BrainMini *app = (BrainMini *)NSApp.delegate;
    __weak typeof(self) weakSelf = self;
    [app run:@"client.py" args:@[@"show", self.jobId] input:nil completion:^(NSData *d, BOOL ok) {
        if (!ok || !d) {
            weakSelf.textView.string = @"No se pudo cargar el detalle. Comprueba la conexión con Gen10.";
            return;
        }
        id obj = [NSJSONSerialization JSONObjectWithData:d options:0 error:nil];
        if (!obj) {
            weakSelf.textView.string = [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding] ?: @"Sin datos.";
            return;
        }
        obj = BrainCleanJSON(obj);
        NSData *pretty = [NSJSONSerialization dataWithJSONObject:obj options:NSJSONWritingPrettyPrinted | NSJSONWritingSortedKeys error:nil];
        weakSelf.textView.string = pretty ? ([[NSString alloc] initWithData:pretty encoding:NSUTF8StringEncoding] ?: @"—") : @"—";
        if ([obj isKindOfClass:NSDictionary.class] && [obj[@"status"] isKindOfClass:NSString.class]) {
            weakSelf.statusLabel.stringValue = [NSString stringWithFormat:@"%@ · %@", weakSelf.jobId ?: @"", obj[@"status"]];
        }
    }];
}

@end

#pragma mark - Popover content

@interface BrainMiniViewController : NSViewController
@property (nonatomic, strong) NSTextField *subtitleLabel;
@property (nonatomic, strong) BrainMetricView *modeMetric;
@property (nonatomic, strong) BrainMetricView *ramMetric;
@property (nonatomic, strong) BrainMetricView *workerMetric;
@property (nonatomic, strong) BrainMetricView *windowMetric;
@property (nonatomic, strong) BrainModeCard *modeCard;
@property (nonatomic, assign) BOOL applyingMode;
@property (nonatomic, strong) BrainBoxView *bannerView;
@property (nonatomic, strong) NSImageView *bannerIcon;
@property (nonatomic, strong) NSTextField *bannerLabel;
@property (nonatomic, strong) BrainPillButton *proposalsTabButton;
@property (nonatomic, strong) BrainPillButton *queueTabButton;
@property (nonatomic, strong) BrainPillButton *runningTabButton;
@property (nonatomic, strong) NSView *contentContainer;
@property (nonatomic, strong) ProposalsViewController *proposalsVC;
@property (nonatomic, strong) QueueViewController *queueVC;
@property (nonatomic, strong) InProgressViewController *inProgressVC;
@property (nonatomic, strong) BrainPillButton *addButton;
@property (nonatomic, strong) BrainPillButton *panelButton;
@property (nonatomic, strong) BrainPillButton *magnitudeButton;
@property (nonatomic, strong) BrainPillButton *autoButton;
@property (nonatomic, strong) BrainPillButton *quitButton;
@property (nonatomic, strong) BrainPillButton *refreshButton;
@property (nonatomic, strong) NSDictionary *nightPolicy;
@property (nonatomic, assign) NSInteger selectedTab;
@property (nonatomic, assign) BOOL refreshFailed;
@property (nonatomic, strong) NSDate *lastRefreshed;
- (void)updateWithSnapshot:(NSDictionary *)snapshot refreshed:(NSDate *)refreshed failed:(BOOL)failed;
- (void)updateAutoButtonState;
@end

@implementation BrainMiniViewController

- (instancetype)init {
    self = [super init];
    if (self) {
        _selectedTab = 0;
        self.preferredContentSize = NSMakeSize(420, 640);
    }
    return self;
}

- (void)loadView {
    self.view = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 420, 640)];
    self.view.wantsLayer = YES;

    NSVisualEffectView *background = [[NSVisualEffectView alloc] initWithFrame:self.view.bounds];
    background.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    background.material = NSVisualEffectMaterialPopover;
    background.blendingMode = NSVisualEffectBlendingModeBehindWindow;
    background.state = NSVisualEffectStateActive;
    [self.view addSubview:background];

    // Header
    NSView *header = [[NSView alloc] initWithFrame:NSZeroRect];
    header.translatesAutoresizingMaskIntoConstraints = NO;
    [header.heightAnchor constraintEqualToConstant:40].active = YES;

    NSView *headerIcon = nil;
    NSImage *headerLogo = BrainLogoImage();
    if (headerLogo) {
        NSImageView *logoView = [[NSImageView alloc] init];
        logoView.translatesAutoresizingMaskIntoConstraints = NO;
        logoView.image = headerLogo;
        logoView.imageScaling = NSImageScaleProportionallyUpOrDown;
        [header addSubview:logoView];
        [NSLayoutConstraint activateConstraints:@[
            [logoView.leadingAnchor constraintEqualToAnchor:header.leadingAnchor],
            [logoView.centerYAnchor constraintEqualToAnchor:header.centerYAnchor],
            [logoView.widthAnchor constraintEqualToConstant:38],
            [logoView.heightAnchor constraintEqualToConstant:38],
        ]];
        headerIcon = logoView;
    } else {
        BrainBoxView *iconTile = [[BrainBoxView alloc] initWithFillColor:[[NSColor controlAccentColor] colorWithAlphaComponent:0.16] strokeColor:[[NSColor controlAccentColor] colorWithAlphaComponent:0.30] cornerRadius:11];
        [header addSubview:iconTile];
        NSImageView *appIcon = [[NSImageView alloc] init];
        appIcon.translatesAutoresizingMaskIntoConstraints = NO;
        appIcon.image = BrainSymbol(@"brain.head.profile", 18, NSFontWeightSemibold) ?: BrainSymbol(@"sparkles", 18, NSFontWeightSemibold);
        appIcon.contentTintColor = BrainAccent();
        appIcon.imageScaling = NSImageScaleProportionallyDown;
        [iconTile addSubview:appIcon];
        [NSLayoutConstraint activateConstraints:@[
            [iconTile.leadingAnchor constraintEqualToAnchor:header.leadingAnchor],
            [iconTile.centerYAnchor constraintEqualToAnchor:header.centerYAnchor],
            [iconTile.widthAnchor constraintEqualToConstant:38],
            [iconTile.heightAnchor constraintEqualToConstant:38],
            [appIcon.centerXAnchor constraintEqualToAnchor:iconTile.centerXAnchor],
            [appIcon.centerYAnchor constraintEqualToAnchor:iconTile.centerYAnchor],
            [appIcon.widthAnchor constraintEqualToConstant:22],
            [appIcon.heightAnchor constraintEqualToConstant:22],
        ]];
        headerIcon = iconTile;
    }

    NSTextField *title = BrainLabel(@"Brain Mini", BrainRoundedFont(16, NSFontWeightBold), [NSColor labelColor], 1);
    self.subtitleLabel = BrainLabel(@"Task Dispatcher", [NSFont systemFontOfSize:10.5 weight:NSFontWeightRegular], [NSColor secondaryLabelColor], 1);
    NSStackView *titleStack = BrainVRow(@[title, self.subtitleLabel], 1, NSLayoutAttributeLeading);
    [header addSubview:titleStack];

    __weak typeof(self) weakSelf = self;
    self.refreshButton = [BrainPillButton buttonWithTitle:@"" symbol:@"arrow.clockwise" style:BrainPillStyleGhost handler:^{
        id<BrainMiniDelegate> d = (id<BrainMiniDelegate>)[NSApp delegate];
        if ([d respondsToSelector:@selector(brainMiniDidRequestRefresh:)]) [d brainMiniDidRequestRefresh:nil];
    }];
    self.refreshButton.iconOnly = YES;
    self.refreshButton.toolTip = @"Actualizar estado";
    [header addSubview:self.refreshButton];

    [NSLayoutConstraint activateConstraints:@[
        [titleStack.leadingAnchor constraintEqualToAnchor:headerIcon.trailingAnchor constant:10],
        [titleStack.centerYAnchor constraintEqualToAnchor:header.centerYAnchor],
        [titleStack.trailingAnchor constraintLessThanOrEqualToAnchor:self.refreshButton.leadingAnchor constant:-8],
        [self.refreshButton.trailingAnchor constraintEqualToAnchor:header.trailingAnchor],
        [self.refreshButton.centerYAnchor constraintEqualToAnchor:header.centerYAnchor],
        [self.refreshButton.widthAnchor constraintEqualToConstant:30],
        [self.refreshButton.heightAnchor constraintEqualToConstant:30],
    ]];

    // Metrics (2 x 2)
    self.modeMetric = [[BrainMetricView alloc] initWithCaption:@"Modo" symbol:@"sun.max.fill" hasProgress:NO];
    self.ramMetric = [[BrainMetricView alloc] initWithCaption:@"RAM disponible" symbol:@"memorychip" hasProgress:YES];
    self.workerMetric = [[BrainMetricView alloc] initWithCaption:@"Worker local" symbol:@"bolt.fill" hasProgress:NO];
    self.windowMetric = [[BrainMetricView alloc] initWithCaption:@"Ventana nocturna" symbol:@"moon.stars.fill" hasProgress:NO];
    NSStackView *row1 = BrainHRow(@[self.modeMetric, self.ramMetric], 8);
    row1.distribution = NSStackViewDistributionFillEqually;
    NSStackView *row2 = BrainHRow(@[self.workerMetric, self.windowMetric], 8);
    row2.distribution = NSStackViewDistributionFillEqually;
    NSStackView *grid = BrainVRow(@[row1, row2], 8, NSLayoutAttributeLeading);
    [NSLayoutConstraint activateConstraints:@[
        [row1.widthAnchor constraintEqualToAnchor:grid.widthAnchor],
        [row2.widthAnchor constraintEqualToAnchor:grid.widthAnchor],
    ]];

    BOOL aiModeActive = [self localAIModeActive];
    NSString *modeTitle = aiModeActive ? @"Volver a modo diario" : @"Poner en modo IA Local";
    NSString *modeSubtitle = [self modeSubtitleForProfile:(aiModeActive ? @"daily" : @"local_ai")];
    self.modeCard = [[BrainModeCard alloc] initWithTitle:modeTitle
                                                subtitle:modeSubtitle
                                                 handler:^{
        [weakSelf toggleMode];
    }];

    // Banner
    self.bannerView = [[BrainBoxView alloc] initWithFillColor:[[NSColor systemOrangeColor] colorWithAlphaComponent:0.12] strokeColor:[[NSColor systemOrangeColor] colorWithAlphaComponent:0.30] cornerRadius:10];
    self.bannerIcon = [[NSImageView alloc] init];
    self.bannerIcon.translatesAutoresizingMaskIntoConstraints = NO;
    self.bannerIcon.image = BrainSymbol(@"exclamationmark.triangle.fill", 12, NSFontWeightSemibold);
    self.bannerIcon.contentTintColor = [NSColor systemOrangeColor];
    self.bannerIcon.imageScaling = NSImageScaleProportionallyDown;
    self.bannerLabel = BrainLabel(@"", [NSFont systemFontOfSize:11 weight:NSFontWeightMedium], [NSColor systemOrangeColor], 3);
    self.bannerLabel.preferredMaxLayoutWidth = 340;
    NSStackView *bannerRow = BrainHRow(@[self.bannerIcon, self.bannerLabel], 7);
    bannerRow.alignment = NSLayoutAttributeCenterY;
    [self.bannerView addSubview:bannerRow];
    [NSLayoutConstraint activateConstraints:@[
        [bannerRow.topAnchor constraintEqualToAnchor:self.bannerView.topAnchor constant:8],
        [bannerRow.leadingAnchor constraintEqualToAnchor:self.bannerView.leadingAnchor constant:10],
        [bannerRow.trailingAnchor constraintEqualToAnchor:self.bannerView.trailingAnchor constant:-10],
        [bannerRow.bottomAnchor constraintEqualToAnchor:self.bannerView.bottomAnchor constant:-8],
        [self.bannerIcon.widthAnchor constraintEqualToConstant:14],
        [self.bannerIcon.heightAnchor constraintEqualToConstant:14],
    ]];
    self.bannerView.hidden = YES;

    // Tabs
    BrainBoxView *tabsTrack = [[BrainBoxView alloc] initWithFillColor:[[NSColor labelColor] colorWithAlphaComponent:0.055] strokeColor:nil cornerRadius:11];
    [tabsTrack.heightAnchor constraintEqualToConstant:34].active = YES;
    self.proposalsTabButton = [BrainPillButton buttonWithTitle:@"Propuestas" symbol:nil style:BrainPillStyleTabSelected handler:^{ [weakSelf selectTab:0]; }];
    self.queueTabButton = [BrainPillButton buttonWithTitle:@"Cola" symbol:nil style:BrainPillStyleTab handler:^{ [weakSelf selectTab:1]; }];
    self.runningTabButton = [BrainPillButton buttonWithTitle:@"En curso" symbol:nil style:BrainPillStyleTab handler:^{ [weakSelf selectTab:2]; }];
    for (BrainPillButton *tab in @[self.proposalsTabButton, self.queueTabButton, self.runningTabButton]) {
        tab.compact = YES;
        tab.horizontalPadding = 6;
    }
    NSStackView *tabsRow = BrainHRow(@[self.proposalsTabButton, self.queueTabButton, self.runningTabButton], 2);
    tabsRow.distribution = NSStackViewDistributionFillEqually;
    [tabsTrack addSubview:tabsRow];
    [NSLayoutConstraint activateConstraints:@[
        [tabsRow.topAnchor constraintEqualToAnchor:tabsTrack.topAnchor constant:3],
        [tabsRow.leadingAnchor constraintEqualToAnchor:tabsTrack.leadingAnchor constant:3],
        [tabsRow.trailingAnchor constraintEqualToAnchor:tabsTrack.trailingAnchor constant:-3],
        [tabsRow.bottomAnchor constraintEqualToAnchor:tabsTrack.bottomAnchor constant:-3],
    ]];

    // Top stack
    NSStackView *topStack = BrainVRow(@[header, grid, self.modeCard, self.bannerView, tabsTrack], 10, NSLayoutAttributeLeading);
    topStack.detachesHiddenViews = YES;
    [topStack setCustomSpacing:12 afterView:header];
    [self.view addSubview:topStack];
    [NSLayoutConstraint activateConstraints:@[
        [topStack.topAnchor constraintEqualToAnchor:self.view.topAnchor constant:14],
        [topStack.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:16],
        [topStack.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-16],
        [topStack.widthAnchor constraintEqualToConstant:388],
        [header.widthAnchor constraintEqualToAnchor:topStack.widthAnchor],
        [grid.widthAnchor constraintEqualToAnchor:topStack.widthAnchor],
        [self.modeCard.widthAnchor constraintEqualToAnchor:topStack.widthAnchor],
        [self.bannerView.widthAnchor constraintEqualToAnchor:topStack.widthAnchor],
        [tabsTrack.widthAnchor constraintEqualToAnchor:topStack.widthAnchor],
    ]];

    // Content
    self.contentContainer = [[NSView alloc] initWithFrame:NSZeroRect];
    self.contentContainer.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.contentContainer];

    self.proposalsVC = [[ProposalsViewController alloc] init];
    self.proposalsVC.delegate = (id<BrainMiniDelegate>)[NSApp delegate];
    self.queueVC = [[QueueViewController alloc] init];
    self.queueVC.delegate = (id<BrainMiniDelegate>)[NSApp delegate];
    self.inProgressVC = [[InProgressViewController alloc] init];
    self.inProgressVC.delegate = (id<BrainMiniDelegate>)[NSApp delegate];

    NSArray<BrainListViewController *> *lists = @[self.proposalsVC, self.queueVC, self.inProgressVC];
    for (BrainListViewController *list in lists) {
        NSView *listView = list.view;
        listView.translatesAutoresizingMaskIntoConstraints = NO;
        [self.contentContainer addSubview:listView];
        [NSLayoutConstraint activateConstraints:@[
            [listView.topAnchor constraintEqualToAnchor:self.contentContainer.topAnchor],
            [listView.leadingAnchor constraintEqualToAnchor:self.contentContainer.leadingAnchor],
            [listView.trailingAnchor constraintEqualToAnchor:self.contentContainer.trailingAnchor],
            [listView.bottomAnchor constraintEqualToAnchor:self.contentContainer.bottomAnchor],
        ]];
        listView.hidden = (list != self.proposalsVC);
    }

    // Footer
    NSView *footer = [[NSView alloc] initWithFrame:NSZeroRect];
    footer.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:footer];
    [NSLayoutConstraint activateConstraints:@[
        [footer.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:16],
        [footer.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-16],
        [footer.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor constant:-14],
        [footer.heightAnchor constraintEqualToConstant:30],
        [self.contentContainer.topAnchor constraintEqualToAnchor:topStack.bottomAnchor constant:10],
        [self.contentContainer.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:14],
        [self.contentContainer.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-14],
        [self.contentContainer.bottomAnchor constraintEqualToAnchor:footer.topAnchor constant:-10],
        [self.contentContainer.heightAnchor constraintGreaterThanOrEqualToConstant:160],
    ]];

    self.addButton = [BrainPillButton buttonWithTitle:@"Nueva propuesta" symbol:@"plus" style:BrainPillStylePrimary handler:^{
        [weakSelf openNewProposal];
    }];
    self.panelButton = [BrainPillButton buttonWithTitle:@"Panel" symbol:@"macwindow" style:BrainPillStyleSecondary handler:^{
        BrainMini *app = (BrainMini *)NSApp.delegate;
        [app openPanel:nil];
    }];
    self.magnitudeButton = [BrainPillButton buttonWithTitle:@"" symbol:@"sparkles" style:BrainPillStyleGhost handler:^{
        [weakSelf openMagnitude];
    }];
    self.magnitudeButton.iconOnly = YES;
    self.magnitudeButton.toolTip = @"Abrir Magnitude (IA local)";
    self.autoButton = [BrainPillButton buttonWithTitle:@"Auto 30 s" symbol:@"arrow.triangle.2.circlepath" style:BrainPillStyleSecondary handler:^{
        BrainMini *app = (BrainMini *)NSApp.delegate;
        [app toggleAuto:nil];
    }];
    self.quitButton = [BrainPillButton buttonWithTitle:@"" symbol:@"power" style:BrainPillStyleGhost handler:^{
        [weakSelf confirmQuit];
    }];
    self.quitButton.iconOnly = YES;
    self.quitButton.toolTip = @"Salir de Brain Mini";
    [footer addSubview:self.addButton];
    [footer addSubview:self.panelButton];
    [footer addSubview:self.magnitudeButton];
    [footer addSubview:self.autoButton];
    [footer addSubview:self.quitButton];
    [NSLayoutConstraint activateConstraints:@[
        [self.addButton.leadingAnchor constraintEqualToAnchor:footer.leadingAnchor],
        [self.addButton.centerYAnchor constraintEqualToAnchor:footer.centerYAnchor],
        [self.quitButton.trailingAnchor constraintEqualToAnchor:footer.trailingAnchor],
        [self.quitButton.centerYAnchor constraintEqualToAnchor:footer.centerYAnchor],
        [self.quitButton.widthAnchor constraintEqualToConstant:30],
        [self.quitButton.heightAnchor constraintEqualToConstant:30],
        [self.autoButton.trailingAnchor constraintEqualToAnchor:self.quitButton.leadingAnchor constant:-6],
        [self.autoButton.centerYAnchor constraintEqualToAnchor:footer.centerYAnchor],
        [self.panelButton.trailingAnchor constraintEqualToAnchor:self.autoButton.leadingAnchor constant:-6],
        [self.panelButton.centerYAnchor constraintEqualToAnchor:footer.centerYAnchor],
        [self.magnitudeButton.trailingAnchor constraintEqualToAnchor:self.panelButton.leadingAnchor constant:-6],
        [self.magnitudeButton.centerYAnchor constraintEqualToAnchor:footer.centerYAnchor],
        [self.magnitudeButton.widthAnchor constraintEqualToConstant:30],
        [self.magnitudeButton.heightAnchor constraintEqualToConstant:30],
        [self.addButton.trailingAnchor constraintLessThanOrEqualToAnchor:self.magnitudeButton.leadingAnchor constant:-6],
    ]];
    [self updateAutoButtonState];
}

- (void)selectTab:(NSInteger)index {
    self.selectedTab = index;
    self.proposalsVC.view.hidden = (index != 0);
    self.queueVC.view.hidden = (index != 1);
    self.inProgressVC.view.hidden = (index != 2);
    self.proposalsTabButton.pillStyle = (index == 0) ? BrainPillStyleTabSelected : BrainPillStyleTab;
    self.queueTabButton.pillStyle = (index == 1) ? BrainPillStyleTabSelected : BrainPillStyleTab;
    self.runningTabButton.pillStyle = (index == 2) ? BrainPillStyleTabSelected : BrainPillStyleTab;
}

- (void)openNewProposal {
    NewProposalViewController *vc = [[NewProposalViewController alloc] init];
    vc.delegate = (id<BrainMiniDelegate>)[NSApp delegate];
    [self presentViewControllerAsModalWindow:vc];
}

- (void)openMagnitude {
    NSString *appPath = @"/Applications/Magnitude.app";
    if ([[NSFileManager defaultManager] fileExistsAtPath:appPath]) {
        NSURL *appURL = [NSURL fileURLWithPath:appPath];
        NSWorkspaceOpenConfiguration *configuration = [NSWorkspaceOpenConfiguration configuration];
        configuration.activates = YES;
        [[NSWorkspace sharedWorkspace] openApplicationAtURL:appURL configuration:configuration completionHandler:nil];
    } else {
        NSURL *url = [NSURL URLWithString:@"http://127.0.0.1:10100"];
        if (url) [[NSWorkspace sharedWorkspace] openURL:url];
    }
}

- (void)confirmQuit {
    [NSApp activateIgnoringOtherApps:YES];
    NSAlert *a = [NSAlert new];
    a.messageText = @"¿Salir de Brain Mini?";
    a.informativeText = @"Puedes volver a abrirla cuando quieras; la cola y el worker siguen funcionando.";
    [a addButtonWithTitle:@"Salir"];
    [a addButtonWithTitle:@"Cancelar"];
    if ([a runModal] == NSAlertFirstButtonReturn) {
        BrainMini *app = (BrainMini *)NSApp.delegate;
        [app quit:nil];
    }
}

- (void)updateAutoButtonState {
    BrainMini *app = (BrainMini *)NSApp.delegate;
    BOOL on = app.timer != nil;
    self.autoButton.pillStyle = on ? BrainPillStyleOn : BrainPillStyleSecondary;
    self.autoButton.toolTip = on ? @"Actualización automática cada 30 s (activada)" : @"Activar actualización automática cada 30 s";
}

- (NSDictionary *)nightPolicyDict {
    if (self.nightPolicy) return self.nightPolicy;
    NSString *runtime = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"BrainRuntime"];
    NSData *data = runtime ? [NSData dataWithContentsOfFile:[runtime stringByAppendingPathComponent:@"night_policy.json"]] : nil;
    NSDictionary *json = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
    self.nightPolicy = [json isKindOfClass:NSDictionary.class] ? json : @{};
    return self.nightPolicy;
}

- (void)updateWindowMetric {
    NSDictionary *policy = [self nightPolicyDict];
    NSDictionary *win = [policy[@"window"] isKindOfClass:NSDictionary.class] ? policy[@"window"] : @{};
    NSInteger startH = 2, startM = 0, endH = 7, endM = 0;
    if ([win[@"start"] isKindOfClass:NSString.class]) {
        NSArray *p = [win[@"start"] componentsSeparatedByString:@":"];
        if (p.count >= 2) { startH = [p[0] integerValue]; startM = [p[1] integerValue]; }
    }
    if ([win[@"end"] isKindOfClass:NSString.class]) {
        NSArray *p = [win[@"end"] componentsSeparatedByString:@":"];
        if (p.count >= 2) { endH = [p[0] integerValue]; endM = [p[1] integerValue]; }
    }
    NSString *startStr = [NSString stringWithFormat:@"%02ld:%02ld", (long)startH, (long)startM];
    NSString *endStr = [NSString stringWithFormat:@"%02ld:%02ld", (long)endH, (long)endM];
    BOOL autoEnabled = policy[@"auto_enabled"] ? [policy[@"auto_enabled"] boolValue] : YES;
    BOOL overrideDay = policy[@"override_day"] ? [policy[@"override_day"] boolValue] : NO;
    NSTimeZone *tz = [NSTimeZone timeZoneWithName:([policy[@"timezone"] isKindOfClass:NSString.class] ? policy[@"timezone"] : @"Europe/Madrid")];
    if (!tz) tz = [NSTimeZone timeZoneWithName:@"Europe/Madrid"];
    NSCalendar *cal = [[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
    cal.timeZone = tz;
    NSDate *now = [NSDate date];
    NSDate *todayStart = BrainDateAtTime(now, startH, startM, cal);
    NSDate *todayEnd = BrainDateAtTime(now, endH, endM, cal);
    BOOL inWindow = NO;
    if (todayStart && todayEnd) {
        inWindow = ([now compare:todayStart] != NSOrderedAscending && [now compare:todayEnd] == NSOrderedAscending);
    }

    [self.windowMetric setSymbol:@"moon.stars.fill"];
    if (!autoEnabled) {
        [self.windowMetric setValue:@"Auto off" detail:[NSString stringWithFormat:@"ventana %@–%@", startStr, endStr] color:[NSColor secondaryLabelColor] progress:-1 barColor:nil];
    } else if (overrideDay) {
        [self.windowMetric setValue:@"Día" detail:@"override activo" color:[NSColor secondaryLabelColor] progress:-1 barColor:nil];
        [self.windowMetric setSymbol:@"sun.max.fill"];
    } else if (inWindow) {
        NSTimeInterval remaining = [todayEnd timeIntervalSinceDate:now];
        NSString *detail = [NSString stringWithFormat:@"hasta las %@ · quedan %@", endStr, BrainDuration(remaining)];
        [self.windowMetric setValue:@"Abierta" detail:detail color:[NSColor systemBlueColor] progress:-1 barColor:nil];
    } else {
        NSDate *nextStart = nil;
        if (todayStart && [now compare:todayStart] == NSOrderedAscending) {
            nextStart = todayStart;
        } else {
            NSDate *tomorrow = [cal dateByAddingUnit:NSCalendarUnitDay value:1 toDate:now options:0];
            nextStart = BrainDateAtTime(tomorrow, startH, startM, cal);
        }
        NSString *detail = nextStart ? [NSString stringWithFormat:@"en %@", BrainDuration([nextStart timeIntervalSinceDate:now])] : [NSString stringWithFormat:@"%@–%@", startStr, endStr];
        [self.windowMetric setValue:startStr detail:detail color:[NSColor labelColor] progress:-1 barColor:nil];
    }
}

- (void)setBannerMessages:(NSArray<NSString *> *)messages error:(BOOL)isError {
    if (messages.count == 0) {
        self.bannerView.hidden = YES;
        return;
    }
    NSColor *tone = isError ? [NSColor systemRedColor] : [NSColor systemOrangeColor];
    self.bannerView.fillColor = [tone colorWithAlphaComponent:0.12];
    self.bannerView.strokeColor = [tone colorWithAlphaComponent:0.30];
    self.bannerIcon.contentTintColor = tone;
    self.bannerIcon.image = BrainSymbol(isError ? @"exclamationmark.triangle.fill" : @"pause.circle.fill", 12, NSFontWeightSemibold) ?: self.bannerIcon.image;
    self.bannerLabel.textColor = tone;
    self.bannerLabel.stringValue = [messages componentsJoinedByString:@"\n"];
    self.bannerView.hidden = NO;
}

- (NSDictionary *)localAIModeConfig {
    NSString *runtime = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"BrainRuntime"];
    NSData *data = runtime ? [NSData dataWithContentsOfFile:[runtime stringByAppendingPathComponent:@"local_ai_mode.json"]] : nil;
    NSDictionary *cfg = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
    return [cfg isKindOfClass:NSDictionary.class] ? cfg : @{};
}

- (BOOL)localAIModeActive {
    NSString *statePath = [NSHomeDirectory() stringByAppendingPathComponent:@".config/local_ai_mode.state"];
    NSString *state = [NSString stringWithContentsOfFile:statePath encoding:NSUTF8StringEncoding error:nil];
    if (!state) return NO;
    state = [state stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    return [state isEqualToString:@"local_ai"];
}

- (NSString *)modeSubtitleForProfile:(NSString *)profile {
    NSDictionary *cfg = [self localAIModeConfig];
    NSDictionary *profiles = [cfg[@"profiles"] isKindOfClass:NSDictionary.class] ? cfg[@"profiles"] : @{};
    NSDictionary *p = [profiles[profile] isKindOfClass:NSDictionary.class] ? profiles[profile] : @{};
    BOOL daily = [profile isEqualToString:@"daily"];
    NSInteger charge = p[@"charge_limit_percent"] ? [p[@"charge_limit_percent"] integerValue] : 70;
    NSInteger bmax = p[@"battery_max_temperature_c"] ? [p[@"battery_max_temperature_c"] integerValue] : (daily ? 35 : 30);
    NSInteger start = p[@"fan_start_temperature_c"] ? [p[@"fan_start_temperature_c"] integerValue] : 55;
    NSInteger fmax = p[@"fan_max_temperature_c"] ? [p[@"fan_max_temperature_c"] integerValue] : (daily ? 90 : 85);
    BOOL turbo = p[@"turbo_boost"] ? [p[@"turbo_boost"] boolValue] : daily;
    return [NSString stringWithFormat:@"Carga %ld%% · batería %ld °C · fan %ld→%ld °C · Turbo %@",
            (long)charge, (long)bmax, (long)start, (long)fmax, turbo ? @"on" : @"off"];
}

- (void)updateModeCard {
    if (self.applyingMode || !self.modeCard) return;
    BOOL active = [self localAIModeActive];
    if (active) {
        [self.modeCard setTitleText:@"Volver a modo diario" subtitle:[self modeSubtitleForProfile:@"daily"]];
    } else {
        [self.modeCard setTitleText:@"Poner en modo IA Local" subtitle:[self modeSubtitleForProfile:@"local_ai"]];
    }
}

- (void)toggleMode {
    if (self.applyingMode) return;
    BOOL wasActive = [self localAIModeActive];
    NSString *command = wasActive ? @"daily" : @"apply";
    NSString *busyTitle = wasActive ? @"Volviendo a modo diario…" : @"Aplicando modo IA Local…";
    self.applyingMode = YES;
    [self.modeCard setTitleText:busyTitle subtitle:@"Ajustando carga, temperatura y ventiladores…"];
    self.modeCard.busy = YES;
    BrainMini *app = (BrainMini *)NSApp.delegate;
    __weak typeof(self) weakSelf = self;
    [app run:@"local_ai_mode.py" args:@[command] input:nil completion:^(NSData *data, BOOL ok) {
        id parsed = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
        if ([parsed isKindOfClass:NSDictionary.class]) parsed = BrainCleanJSON(parsed);
        NSDictionary *result = [parsed isKindOfClass:NSDictionary.class] ? parsed : nil;
        BOOL success = ok && [result[@"ok"] boolValue];
        weakSelf.applyingMode = NO;
        weakSelf.modeCard.busy = NO;
        [weakSelf updateModeCard];
        if (success) {
            NSDictionary *bat = [result[@"battery"] isKindOfClass:NSDictionary.class] ? result[@"battery"] : @{};
            NSDictionary *fans = [result[@"fans"] isKindOfClass:NSDictionary.class] ? result[@"fans"] : @{};
            NSDictionary *hp = [result[@"heatprotect"] isKindOfClass:NSDictionary.class] ? result[@"heatprotect"] : @{};
            NSDictionary *applied = [result[@"applied"] isKindOfClass:NSDictionary.class] ? result[@"applied"] : @{};
            NSArray *warnings = [result[@"warnings"] isKindOfClass:NSArray.class] ? result[@"warnings"] : @[];
            BOOL daily = [command isEqualToString:@"daily"];
            NSString *state = [hp[@"state"] isKindOfClass:NSString.class] ? hp[@"state"] : @"";
            NSString *batteryText = [NSString stringWithFormat:@"Batería: %@%% · %@ °C · %@.",
                bat[@"percent"] ?: @"—",
                bat[@"temperature_c"] ?: @"—",
                [bat[@"charging"] boolValue] ? @"cargando" : (state.length ? [NSString stringWithFormat:@"carga pausada (%@)", state] : @"carga pausada")];
            id turboState = applied[@"turbo_boost_state"];
            NSString *turboText = [turboState isKindOfClass:NSNumber.class] ? ([turboState boolValue] ? @"activado" : @"desactivado") : @"—";
            NSMutableString *msg = [NSMutableString stringWithFormat:@"Carga limitada al %@%% y protección térmica de batería a %@ °C. Ventiladores: %@ de %@ a %@ °C. Turbo Boost: %@.\n%@",
                applied[@"charge_limit_percent"] ?: hp[@"charge_limit_percent"] ?: @70,
                applied[@"battery_max_temperature_c"] ?: hp[@"max_temperature_c"] ?: (daily ? @35 : @30),
                fans[@"expected_sensor"] ?: @"CPU Core (average)",
                applied[@"fan_start_temperature_c"] ?: fans[@"expected_start_c"] ?: @55,
                applied[@"fan_max_temperature_c"] ?: fans[@"expected_max_c"] ?: (daily ? @90 : @85),
                turboText,
                batteryText];
            if (warnings.count) {
                [msg appendFormat:@"\nAvisos: %@", [warnings componentsJoinedByString:@" · "]];
            }
            BrainAlert(daily ? @"Modo diario activado" : @"Modo IA Local activado", msg);
        } else {
            NSString *err = result[@"error"] ?: @"No se pudo ejecutar el script de modo.";
            BrainAlert(@"No se pudo cambiar el modo", err);
        }
    }];
}

- (void)updateWithSnapshot:(NSDictionary *)snapshot refreshed:(NSDate *)refreshed failed:(BOOL)failed {
    [self view];
    self.lastRefreshed = refreshed;
    self.refreshFailed = failed;

    NSArray *jobs = [snapshot[@"jobs"] isKindOfClass:NSArray.class] ? snapshot[@"jobs"] : @[];
    NSInteger proposedCount = 0;
    NSInteger queueCount = 0;
    NSInteger activeCount = 0;
    for (NSDictionary *j in jobs) {
        if (![j isKindOfClass:NSDictionary.class]) continue;
        NSString *status = [j[@"status"] isKindOfClass:NSString.class] ? j[@"status"] : @"";
        if ([status isEqualToString:@"proposed"]) proposedCount++;
        else if ([status isEqualToString:@"queued"] || [status isEqualToString:@"scheduled"]) queueCount++;
        else if ([@[@"running", @"interrupted", @"awaiting_review", @"awaiting_agent"] containsObject:status]) activeCount++;
    }

    // Header subtitle
    if (failed) {
        self.subtitleLabel.stringValue = refreshed ? [NSString stringWithFormat:@"Sin conexión · último estado %@", BrainAgo(refreshed)] : @"Sin conexión con Gen10";
        self.subtitleLabel.textColor = [NSColor systemOrangeColor];
    } else {
        self.subtitleLabel.stringValue = [NSString stringWithFormat:@"Task Dispatcher · actualizado %@", BrainAgo(refreshed)];
        self.subtitleLabel.textColor = [NSColor secondaryLabelColor];
    }

    NSDictionary *memory = [snapshot[@"memory"] isKindOfClass:NSDictionary.class] ? snapshot[@"memory"] : nil;
    NSDictionary *report = [memory[@"report"] isKindOfClass:NSDictionary.class] ? memory[@"report"] : nil;
    NSDictionary *runtime = [report[@"runtime"] isKindOfClass:NSDictionary.class] ? report[@"runtime"] : nil;
    NSString *activeAlias = [runtime[@"active_alias"] isKindOfClass:NSString.class] ? runtime[@"active_alias"] : nil;
    if (activeAlias.length && ![activeAlias isEqualToString:@"other"]) {
        [self.modeMetric setSymbol:@"cpu"];
        [self.modeMetric setValue:@"IA local" detail:activeAlias color:[NSColor systemGreenColor] progress:-1 barColor:nil];
    } else {
        NSDictionary *policy = [self nightPolicyDict];
        BOOL autoEnabled = policy[@"auto_enabled"] ? [policy[@"auto_enabled"] boolValue] : YES;
        [self.modeMetric setSymbol:@"sun.max.fill"];
        [self.modeMetric setValue:@"Día" detail:(autoEnabled ? @"Auto nocturno activo" : @"Auto nocturno desactivado") color:[NSColor labelColor] progress:-1 barColor:nil];
    }

    // RAM: usar el margen vivo de macOS (vm_stat/memory_pressure), no un snapshot cacheado de Magnitude.
    NSDictionary *metrics = [report[@"metrics"] isKindOfClass:NSDictionary.class] ? report[@"metrics"] : nil;
    NSNumber *liveHeadroom = [metrics[@"estimated_headroom_gib"] isKindOfClass:NSNumber.class] ? metrics[@"estimated_headroom_gib"] : nil;
    NSNumber *availableValue = liveHeadroom ?: ([runtime[@"available_gib"] isKindOfClass:NSNumber.class] ? runtime[@"available_gib"] : nil);
    if (availableValue != nil) {
        double available = [availableValue doubleValue];
        NSDictionary *small = [report[@"models"][@"small"] isKindOfClass:NSDictionary.class] ? report[@"models"][@"small"] : nil;
        double threshold = small[@"required_gib"] ? [small[@"required_gib"] doubleValue] : 15.0;
        if (threshold <= 0) threshold = 15.0;
        NSColor *tone = available >= threshold ? [NSColor systemGreenColor] : (available >= threshold * 0.8 ? [NSColor systemOrangeColor] : [NSColor systemRedColor]);
        CGFloat progress = (CGFloat)MIN(1.0, MAX(0.0, available / threshold));
        NSString *detail = [NSString stringWithFormat:@"mín. %.0f GiB para cargar", threshold];
        [self.ramMetric setValue:[NSString stringWithFormat:@"%.1f GiB", available] detail:detail color:tone progress:progress barColor:tone];
        if (metrics) {
            self.ramMetric.toolTip = [NSString stringWithFormat:@"Margen vivo del sistema: %.2f GiB (libre %.2f GiB, caché descontada %.2f GiB, comprimida %.2f GiB, presión libre %@%%).",
                available,
                [metrics[@"free_gib"] doubleValue],
                [metrics[@"discounted_cache_gib"] doubleValue],
                [metrics[@"compressed_physical_gib"] doubleValue],
                metrics[@"pressure_free_pct"] ?: @"—"];
        }
    } else if (report && [report[@"status"] isEqualToString:@"unavailable"]) {
        [self.ramMetric setValue:@"—" detail:@"telemetría no disponible" color:[NSColor secondaryLabelColor] progress:0 barColor:[NSColor tertiaryLabelColor]];
    } else {
        [self.ramMetric setValue:@"—" detail:@"sin telemetría" color:[NSColor secondaryLabelColor] progress:0 barColor:[NSColor tertiaryLabelColor]];
    }

    // Worker
    NSDictionary *worker = [snapshot[@"worker"] isKindOfClass:NSDictionary.class] ? snapshot[@"worker"] : nil;
    NSInteger running = [snapshot[@"running"] integerValue];
    NSInteger capacity = [snapshot[@"capacity"] integerValue] ?: 1;
    BOOL paused = snapshot[@"paused"] ? [snapshot[@"paused"] boolValue] : NO;
    if (!snapshot) {
        [self.workerMetric setValue:@"—" detail:@"sin datos" color:[NSColor secondaryLabelColor] progress:-1 barColor:nil];
    } else if (!worker || ![worker[@"online"] boolValue]) {
        [self.workerMetric setValue:@"Sin conexión" detail:@"Mac sin heartbeat" color:[NSColor systemRedColor] progress:-1 barColor:nil];
    } else {
        NSString *state = [worker[@"state"] isKindOfClass:NSString.class] ? worker[@"state"] : @"";
        NSString *value = @"En línea";
        if (paused) value = @"En pausa";
        else if ([state isEqualToString:@"idle"]) value = @"Inactivo";
        else if ([state isEqualToString:@"busy"] || [state isEqualToString:@"working"]) value = @"Trabajando";
        else if ([state isEqualToString:@"preloading"]) value = @"Precargando";
        else if (state.length) value = [[state substringToIndex:1].uppercaseString stringByAppendingString:[state substringFromIndex:1]];
        NSString *detail = [NSString stringWithFormat:@"%@ · %ld/%ld activa", (paused ? @"Cola en pausa" : @"En línea"), (long)running, (long)capacity];
        [self.workerMetric setValue:value detail:detail color:(paused ? [NSColor systemOrangeColor] : [NSColor systemGreenColor]) progress:-1 barColor:nil];
    }

    [self updateWindowMetric];

    // Banner
    NSMutableArray<NSString *> *errors = [NSMutableArray array];
    NSMutableArray<NSString *> *warnings = [NSMutableArray array];
    if (!snapshot) {
        [errors addObject:@"Sin conexión con Gen10."];
    } else {
        if (failed) [errors addObject:@"No se pudo actualizar; se muestra el último estado disponible."];
        if (worker && ![worker[@"online"] boolValue]) [errors addObject:@"Worker Mac desconectado."];
        if (report && [report[@"status"] isEqualToString:@"unavailable"]) [warnings addObject:@"Telemetría de memoria no disponible."];
    }
    if (snapshot && paused) [warnings addObject:@"Cola pausada: no se lanzarán trabajos nuevos."];
    if (errors.count) {
        [errors addObjectsFromArray:warnings];
        [self setBannerMessages:errors error:YES];
    } else if (warnings.count) {
        [self setBannerMessages:warnings error:NO];
    } else {
        [self setBannerMessages:@[] error:NO];
    }

    // Tabs
    self.proposalsTabButton.pillTitle = proposedCount > 0 ? [NSString stringWithFormat:@"Propuestas · %ld", (long)proposedCount] : @"Propuestas";
    self.queueTabButton.pillTitle = queueCount > 0 ? [NSString stringWithFormat:@"Cola · %ld", (long)queueCount] : @"Cola";
    self.runningTabButton.pillTitle = activeCount > 0 ? [NSString stringWithFormat:@"En curso · %ld", (long)activeCount] : @"En curso";

    [self.proposalsVC updateWithSnapshot:snapshot ?: @{}];
    [self.queueVC updateWithSnapshot:snapshot ?: @{}];
    [self.inProgressVC updateWithSnapshot:snapshot ?: @{}];
    [self updateAutoButtonState];
    [self updateModeCard];
}

@end

#pragma mark - App delegate

@implementation BrainMini

- (NSString *)runtime {
    return [[NSBundle mainBundle] objectForInfoDictionaryKey:@"BrainRuntime"];
}

- (NSString *)python {
    return [[NSBundle mainBundle] objectForInfoDictionaryKey:@"BrainPython"] ?: @"/usr/local/bin/python3";
}

- (NSDictionary *)environment {
    NSMutableDictionary *e = [[[NSProcessInfo processInfo] environment] mutableCopy];
    e[@"PATH"] = @"/usr/local/bin:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin";
    e[@"HOME"] = NSHomeDirectory();
    return e;
}

- (void)applicationDidFinishLaunching:(NSNotification *)n {
    [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];

    self.statusItem = [[NSStatusBar systemStatusBar] statusItemWithLength:NSVariableStatusItemLength];
    self.statusItem.button.image = BrainMenuLogoImage() ?: BrainSymbol(@"brain.head.profile", 14, NSFontWeightMedium) ?: BrainSymbol(@"sparkles", 14, NSFontWeightMedium);
    self.statusItem.button.imagePosition = NSImageLeading;
    self.statusItem.button.title = @" Brain · …";
    self.statusItem.button.toolTip = @"Brain Task Dispatcher";
    self.statusItem.button.target = self;
    self.statusItem.button.action = @selector(togglePopover:);

    self.popover = [[NSPopover alloc] init];
    self.popover.behavior = NSPopoverBehaviorTransient;
    self.popover.animates = YES;
    self.popoverContent = [[BrainMiniViewController alloc] init];
    self.popover.contentViewController = self.popoverContent;
    self.popover.contentSize = NSMakeSize(420, 640);

    [self refresh];
}

- (BOOL)fresh {
    return !self.failed && self.refreshed && -self.refreshed.timeIntervalSinceNow < 60;
}

- (NSArray *)jobs {
    return [self.snapshot[@"jobs"] isKindOfClass:NSArray.class] ? self.snapshot[@"jobs"] : @[];
}

- (void)refresh {
    if (self.busy) return;
    self.busy = YES;
    [self run:@"client.py" args:@[@"status"] input:nil completion:^(NSData *d, BOOL ok) {
        self.busy = NO;
        id obj = ok ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
        if ([obj isKindOfClass:NSDictionary.class]) obj = BrainCleanJSON(obj);
        self.failed = ![obj isKindOfClass:NSDictionary.class];
        if (!self.failed) {
            self.snapshot = obj;
            self.refreshed = [NSDate date];
        }
        [self updateStatusItem];
        [self.popoverContent updateWithSnapshot:self.snapshot refreshed:self.refreshed failed:self.failed];
    }];
}

- (void)refreshAction:(id)sender {
    [self refresh];
}

- (void)toggleAuto:(id)sender {
    if (self.timer) {
        [self.timer invalidate];
        self.timer = nil;
    } else {
        self.timer = [NSTimer scheduledTimerWithTimeInterval:30 target:self selector:@selector(refreshAction:) userInfo:nil repeats:YES];
        [self refresh];
    }
    [self updateStatusItem];
    [self.popoverContent updateAutoButtonState];
}

- (void)updateStatusItem {
    NSArray *jobs = [self jobs];
    NSInteger pending = 0;
    for (NSDictionary *j in jobs) if ([j isKindOfClass:NSDictionary.class] && [j[@"status"] isEqualToString:@"proposed"]) pending++;
    NSInteger running = [self.snapshot[@"running"] integerValue];

    NSString *title;
    if (self.failed) title = @" !";
    else if (!self.snapshot) title = @" …";
    else if (pending > 0) title = [NSString stringWithFormat:@" %ld/1 · %ld", (long)running, (long)pending];
    else title = [NSString stringWithFormat:@" %ld/1", (long)running];

    NSImage *img = self.failed
        ? (BrainSymbol(@"exclamationmark.triangle.fill", 14, NSFontWeightMedium) ?: BrainSymbol(@"sparkles", 14, NSFontWeightMedium))
        : (BrainMenuLogoImage() ?: BrainSymbol(@"brain.head.profile", 14, NSFontWeightMedium) ?: BrainSymbol(@"sparkles", 14, NSFontWeightMedium));
    if (img) {
        self.statusItem.button.image = img;
        self.statusItem.button.imagePosition = NSImageLeading;
        self.statusItem.button.imageScaling = NSImageScaleProportionallyDown;
    }
    self.statusItem.button.title = title;
    self.statusItem.button.toolTip = self.failed ? @"Brain Mini · sin conexión" : @"Brain Mini · Task Dispatcher";
}

- (void)togglePopover:(id)sender {
    if (self.popover.isShown) {
        [self.popover close];
    } else {
        [self refresh];
        [self.popover showRelativeToRect:self.statusItem.button.bounds ofView:self.statusItem.button preferredEdge:NSMinYEdge];
    }
}

- (void)run:(NSString *)script args:(NSArray *)args input:(NSData *)input completion:(void (^)(NSData *, BOOL))done {
    NSString *path = [[self runtime] stringByAppendingPathComponent:script];
    NSString *python = [self python];
    NSDictionary *env = [self environment];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        NSTask *p = [NSTask new];
        p.executableURL = [NSURL fileURLWithPath:python];
        p.arguments = [@[path] arrayByAddingObjectsFromArray:args];
        p.environment = env;
        NSPipe *out = [NSPipe pipe];
        p.standardOutput = out;
        p.standardError = [NSFileHandle fileHandleWithNullDevice];
        NSPipe *in = [NSPipe pipe];
        p.standardInput = input ? in : [NSFileHandle fileHandleWithNullDevice];
        NSError *err = nil;
        if (![p launchAndReturnError:&err]) {
            dispatch_async(dispatch_get_main_queue(), ^{ done(nil, NO); });
            return;
        }
        if (input) {
            [in.fileHandleForWriting writeData:input];
            [in.fileHandleForWriting closeFile];
        }
        NSData *data = [out.fileHandleForReading readDataToEndOfFile];
        [p waitUntilExit];
        BOOL ok = p.terminationStatus == 0;
        dispatch_async(dispatch_get_main_queue(), ^{ done(data, ok); });
    });
}

- (void)perform:(NSString *)script args:(NSArray *)args input:(NSData *)data {
    [self run:script args:args input:data completion:^(NSData *d, BOOL ok) {
        [self alert:ok ? @"Operación registrada" : @"No se pudo completar"
               text:ok ? @"Consulta el estado actualizado en el menú." : @"Comprueba la conexión y el estado de la cola antes de reintentar."
            confirm:nil];
        [self refresh];
    }];
}

- (BOOL)alert:(NSString *)title text:(NSString *)text confirm:(NSString *)confirm {
    [NSApp activateIgnoringOtherApps:YES];
    NSAlert *a = [NSAlert new];
    a.messageText = title;
    a.informativeText = text;
    [a addButtonWithTitle:confirm ?: @"Aceptar"];
    if (confirm) [a addButtonWithTitle:@"Cancelar"];
    return [a runModal] == NSAlertFirstButtonReturn;
}

#pragma mark - BrainMiniDelegate

- (void)brainMiniDidRequestRefresh:(id)sender {
    [self refresh];
}

- (void)brainMini:(id)sender didSelectProposal:(NSDictionary *)proposal {
    ProposalDetailViewController *detailVC = [[ProposalDetailViewController alloc] init];
    detailVC.proposal = proposal;
    detailVC.delegate = self;
    [self.popoverContent presentViewControllerAsModalWindow:detailVC];
}

- (void)brainMini:(id)sender didRequestJobDetail:(NSString *)jobId {
    JobDetailViewController *vc = [[JobDetailViewController alloc] init];
    vc.jobId = jobId;
    [self.popoverContent presentViewControllerAsModalWindow:vc];
}

- (void)brainMini:(id)sender didCreateProposal:(NSDictionary *)proposal {
    NSString *taskId = [@"MENU-" stringByAppendingString:NSUUID.UUID.UUIDString];
    NSMutableDictionary *task = [@{
        @"id": taskId,
        @"title": proposal[@"title"] ?: proposal[@"objective"] ?: @"",
        @"project": proposal[@"project"],
        @"objective": proposal[@"objective"],
        @"category": proposal[@"category"] ?: @"summary",
        @"risk": proposal[@"risk"] ?: @"low",
        @"complexity": proposal[@"complexity"] ?: @"low",
        @"priority": proposal[@"priority"] ?: @50,
        @"actions": @[@"draft"],
        @"skills": @[],
        @"input": @{@"text": proposal[@"objective"]},
        @"acceptance": proposal[@"acceptance"] ?: @[],
        @"budget": @{@"max_output_tokens": @512, @"max_runtime_minutes": @10, @"paid_api_allowed": @NO}
    } mutableCopy];
    if (proposal[@"plan"]) task[@"plan"] = proposal[@"plan"];
    NSData *d = [NSJSONSerialization dataWithJSONObject:task options:0 error:nil];
    NSString *destination = proposal[@"destination"] ?: @"";
    NSString *decision = nil;
    if ([destination isEqualToString:@"Ahora"]) decision = @"now";
    else if ([destination isEqualToString:@"Cola"]) decision = @"queue";
    else if ([destination rangeOfString:@"noche"].location != NSNotFound) decision = @"night";
    else if ([destination isEqualToString:@"Chat"]) decision = @"chat";
    [self run:@"client.py" args:@[@"propose", @"-"] input:d completion:^(NSData *out, BOOL ok) {
        if (!ok) {
            [self alert:@"No se pudo registrar" text:@"Comprueba la conexión con Gen10 y los datos del plan." confirm:nil];
            [self refresh];
            return;
        }
        if (decision) {
            NSString *evidence = [NSString stringWithFormat:@"Confirmación explícita del usuario desde Brain Mini (%@)", destination];
            [self run:@"client.py" args:@[@"decide", taskId, decision, @"--evidence", evidence] input:nil completion:^(NSData *d2, BOOL ok2) {
                if (!ok2) [self alert:@"Propuesta registrada; decisión no aplicada" text:@"La propuesta quedó pendiente. Puedes decidirla desde el menú." confirm:nil];
                [self refresh];
            }];
        } else {
            [self alert:@"Propuesta registrada" text:@"Queda pendiente de tu decisión." confirm:nil];
            [self refresh];
        }
    }];
}

- (void)brainMini:(id)sender didDecideProposal:(NSString *)proposalId decision:(NSString *)decision {
    if (![self fresh]) { [self refresh]; return; }
    NSString *evidence = [NSString stringWithFormat:@"Confirmación explícita del usuario desde Brain Mini: %@", decision];
    NSString *decisionLabel = [decision isEqualToString:@"now"] ? @"Ahora" : ([decision isEqualToString:@"queue"] ? @"Cola" : ([decision isEqualToString:@"night"] ? @"Noche" : ([decision isEqualToString:@"chat"] ? @"Chat" : ([decision isEqualToString:@"decline"] ? @"Descartar" : decision))));
    if ([self alert:[NSString stringWithFormat:@"Confirmar: %@", decisionLabel] text:[NSString stringWithFormat:@"Tarea: %@. Confirma la decisión explícita. No interrumpe trabajo activo.", proposalId] confirm:@"Confirmar"]) {
        [self perform:@"client.py" args:@[@"decide", proposalId, decision, @"--evidence", evidence] input:nil];
    }
}

- (void)brainMini:(id)sender didSendReply:(NSString *)proposalId reply:(NSString *)reply {
    NSLog(@"Reply to %@: %@", proposalId, reply);
}

- (void)brainMiniDidRequestAttachPlan:(id)sender completion:(void (^)(NSString *path))completion {
    NSOpenPanel *panel = [NSOpenPanel openPanel];
    panel.allowedFileTypes = @[@"md", @"markdown", @"txt", @"text"];
    panel.allowsMultipleSelection = NO;
    panel.canChooseDirectories = NO;
    panel.canChooseFiles = YES;
    panel.message = @"Selecciona un archivo de plan Markdown (.md)";
    if ([panel runModal] == NSModalResponseOK && panel.URLs.count > 0) {
        completion(panel.URLs[0].path);
    } else {
        completion(nil);
    }
}

- (void)brainMini:(id)sender didPreviewPlan:(NSString *)path {
    NSString *content = [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:nil];
    if (!content) {
        [self alert:@"No se pudo abrir el plan" text:@"Comprueba que el archivo sea Markdown UTF-8." confirm:nil];
        return;
    }
    [NSApp activateIgnoringOtherApps:YES];
    NSAlert *alert = [NSAlert new];
    alert.messageText = [path lastPathComponent];
    alert.informativeText = @"Vista previa del plan (solo lectura)";
    [alert addButtonWithTitle:@"Cerrar"];
    NSScrollView *sv = [[NSScrollView alloc] initWithFrame:NSMakeRect(0, 0, 520, 320)];
    sv.hasVerticalScroller = YES;
    sv.autohidesScrollers = YES;
    sv.borderType = NSBezelBorder;
    NSTextView *tv = [[NSTextView alloc] initWithFrame:sv.bounds];
    tv.autoresizingMask = NSViewWidthSizable;
    tv.editable = NO;
    tv.selectable = YES;
    tv.richText = NO;
    tv.font = [NSFont monospacedSystemFontOfSize:11 weight:NSFontWeightRegular];
    tv.string = content;
    tv.textContainerInset = NSMakeSize(8, 8);
    tv.horizontallyResizable = NO;
    tv.textContainer.widthTracksTextView = YES;
    [sv setDocumentView:tv];
    alert.accessoryView = sv;
    [alert runModal];
}

- (void)mode:(NSMenuItem *)sender {
    if (![self fresh]) return;
    NSString *m = sender.representedObject;
    NSString *msg = [m isEqualToString:@"96k"] ? @"El Qwen se ajustará a 96K; las tareas del worker quedarán bloqueadas por certificación. No se modifica ZCode." : @"El Qwen vuelve a 8K certificado. Termina toda inferencia ZCode/Pi antes. La cola aprobada podrá arrancar automáticamente.";
    if ([self alert:@"Cambiar modo Magnitude" text:[msg stringByAppendingString:@" Confirma que no hay inferencia directa activa."] confirm:@"Cambiar modo"]) {
        [self perform:@"switch-context.py" args:@[m] input:nil];
    }
}

- (void)openPanel:(id)sender {
    NSURL *u = [NSURL URLWithString:@"http://127.0.0.1:17654/"];
    NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:@"http://127.0.0.1:17654/api/status"]];
    r.timeoutInterval = 3;
    [[[NSURLSession sharedSession] dataTaskWithRequest:r completionHandler:^(NSData *d, NSURLResponse *resp, NSError *e) {
        dispatch_async(dispatch_get_main_queue(), ^{
            id j = d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
            if ([j isKindOfClass:NSDictionary.class] && j[@"worker"] && j[@"jobs"]) {
                [[NSWorkspace sharedWorkspace] openURL:u];
                return;
            }
            if (self.dashboard.running) {
                [self alert:@"Panel iniciándose" text:@"Espera unos segundos y vuelve a abrirlo." confirm:nil];
                return;
            }
            NSTask *p = [NSTask new];
            p.executableURL = [NSURL fileURLWithPath:[self python]];
            p.arguments = @[[[self runtime] stringByAppendingPathComponent:@"dashboard.py"], @"--approve"];
            p.environment = [self environment];
            p.standardOutput = p.standardError = [NSFileHandle fileHandleWithNullDevice];
            NSError *err = nil;
            if ([p launchAndReturnError:&err]) {
                self.dashboard = p;
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 1500 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
                    if (p.running) [[NSWorkspace sharedWorkspace] openURL:u];
                    else [self alert:@"Panel no disponible" text:@"Comprueba el puerto local 17654." confirm:nil];
                });
            } else [self alert:@"Panel no disponible" text:@"No se pudo arrancar el servicio local." confirm:nil];
        });
    }] resume];
}

- (void)quit:(id)sender {
    if (self.dashboard.running) [self.dashboard terminate];
    [NSApp terminate:nil];
}

@end

static BOOL BrainAutomationOK(void) {
    NSTask *task = [NSTask new];
    task.executableURL = [NSURL fileURLWithPath:@"/usr/bin/osascript"];
    task.arguments = @[@"-e", @"tell application \"System Events\" to get name of first process whose frontmost is true"];
    NSPipe *out = [NSPipe pipe];
    task.standardOutput = out;
    task.standardError = [NSFileHandle fileHandleWithNullDevice];
    NSError *err = nil;
    if (![task launchAndReturnError:&err]) return NO;
    NSData *d = [out.fileHandleForReading readDataToEndOfFile];
    [task waitUntilExit];
    return task.terminationStatus == 0 && d.length > 0;
}

static int BrainRunOnboarding(void) {
    @autoreleasepool {
        [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
        [NSApp activateIgnoringOtherApps:YES];
        NSDictionary *options = @{(__bridge id)kAXTrustedCheckOptionPrompt: @YES};
        AXIsProcessTrustedWithOptions((__bridge CFDictionaryRef)options);
        BrainAutomationOK();
        while (true) {
            BOOL ax = AXIsProcessTrusted();
            BOOL autoOK = BrainAutomationOK();
            NSAlert *alert = [NSAlert new];
            alert.messageText = @"Permisos de Brain Mini";
            alert.informativeText = [NSString stringWithFormat:
                @"Accesibilidad: %@\nAutomatización (System Events): %@\n\nActiva Brain Mini en Ajustes del Sistema → Privacidad y seguridad → Accesibilidad y acepta el aviso de Automatización. Solo hace falta la primera vez.",
                ax ? @"concedida" : @"pendiente", autoOK ? @"concedida" : @"pendiente"];
            [alert addButtonWithTitle:@"Comprobar de nuevo"];
            [alert addButtonWithTitle:@"Abrir Accesibilidad"];
            [alert addButtonWithTitle:@"Abrir Automatización"];
            [alert addButtonWithTitle:@"Cerrar"];
            NSModalResponse resp = [alert runModal];
            if (resp == NSAlertFirstButtonReturn) continue;
            if (resp == NSAlertSecondButtonReturn) {
                [[NSWorkspace sharedWorkspace] openURL:[NSURL URLWithString:@"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"]];
                continue;
            }
            if (resp == NSAlertThirdButtonReturn) {
                [[NSWorkspace sharedWorkspace] openURL:[NSURL URLWithString:@"x-apple.systempreferences:com.apple.preference.security?Privacy_Automation"]];
                continue;
            }
            break;
        }
    }
    return 0;
}

int main(int argc, const char *argv[]) {
    if (argc > 1 && strcmp(argv[1], "--onboard") == 0) {
        @autoreleasepool {
            [NSApplication sharedApplication];
            return BrainRunOnboarding();
        }
    }
    @autoreleasepool {
        NSApplication *app = [NSApplication sharedApplication];
        BrainMini *delegate = [BrainMini new];
        app.delegate = delegate;
        [app run];
    }
    return 0;
}
