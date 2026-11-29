// WeChatGlass - 微信液态玻璃悬浮底栏 / 弹出面板 / 设置入口
// 目标: iOS 26.x + 微信 8.0.80 (低版本系统自动退化为系统模糊)
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>

#pragma mark - Prefs

static NSString *const kChanged = @"WCGChanged";
static BOOL WCGBool(NSString *k, BOOL d) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:k];
    return v ? [v boolValue] : d;
}
static CGFloat WCGFloat(NSString *k, CGFloat d) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:k];
    return v ? [v doubleValue] : d;
}

#pragma mark - Glass helper

static UIVisualEffectView *WCGMakeGlass(CGFloat radius) {
    UIVisualEffect *eff = nil;
    Class g = NSClassFromString(@"UIGlassEffect");
    if (g && WCGBool(@"WCG_glass", YES)) {
        SEL s = NSSelectorFromString(@"effectWithStyle:");
        if ([g respondsToSelector:s]) {
            eff = ((id (*)(Class, SEL, NSInteger))objc_msgSend)(g, s, 0); // regular
        }
        @try { [(NSObject *)eff setValue:@YES forKey:@"interactive"]; } @catch (...) {}
    }
    if (!eff) eff = [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterial];
    UIVisualEffectView *v = [[UIVisualEffectView alloc] initWithEffect:eff];
    if (radius > 0) {
        v.layer.cornerRadius = radius;
        v.layer.cornerCurve = kCACornerCurveContinuous;
        v.clipsToBounds = YES;
    }
    return v;
}

static UIImage *WCGSym(NSString *name, CGFloat size) {
    UIImageSymbolConfiguration *c = [UIImageSymbolConfiguration configurationWithPointSize:size weight:UIImageSymbolWeightRegular];
    return [UIImage systemImageNamed:name withConfiguration:c];
}


#pragma mark - Shapes (按视频逐像素实测)
// 底栏: 高 58pt, 顶边中间比两侧低 8.5pt(下凹弧), 上圆角 17x11, 下圆角 24x19, 左右各留 33pt
// 面板: 圆角 28, 底边中间比两侧低 10pt(下凸弧), 与底栏顶边平行
static UIBezierPath *WCGBarPath(CGRect r) {
    CGFloat W = r.size.width, H = r.size.height, s = H / 58.0;
    CGFloat sag = 8.5 * s, tx = 17 * s, ty = 11 * s, bx = 24 * s, by = 19 * s, k = 0.5523;
    UIBezierPath *p = [UIBezierPath bezierPath];
    [p moveToPoint:CGPointMake(0, ty)];
    [p addCurveToPoint:CGPointMake(tx, 0) controlPoint1:CGPointMake(0, ty * (1 - k)) controlPoint2:CGPointMake(tx * (1 - k), 0)];
    [p addQuadCurveToPoint:CGPointMake(W - tx, 0) controlPoint:CGPointMake(W / 2, 2 * sag)];
    [p addCurveToPoint:CGPointMake(W, ty) controlPoint1:CGPointMake(W - tx * (1 - k), 0) controlPoint2:CGPointMake(W, ty * (1 - k))];
    [p addLineToPoint:CGPointMake(W, H - by)];
    [p addCurveToPoint:CGPointMake(W - bx, H) controlPoint1:CGPointMake(W, H - by * (1 - k)) controlPoint2:CGPointMake(W - bx * (1 - k), H)];
    [p addLineToPoint:CGPointMake(bx, H)];
    [p addCurveToPoint:CGPointMake(0, H - by) controlPoint1:CGPointMake(bx * (1 - k), H) controlPoint2:CGPointMake(0, H - by * (1 - k))];
    [p closePath];
    return p;
}
static UIBezierPath *WCGCardPath(CGSize sz) {
    CGFloat W = sz.width, H = sz.height, r = 28, sag = 10, k = 0.5523, B = H - sag;
    UIBezierPath *p = [UIBezierPath bezierPath];
    [p moveToPoint:CGPointMake(r, 0)];
    [p addLineToPoint:CGPointMake(W - r, 0)];
    [p addCurveToPoint:CGPointMake(W, r) controlPoint1:CGPointMake(W - r * (1 - k), 0) controlPoint2:CGPointMake(W, r * (1 - k))];
    [p addLineToPoint:CGPointMake(W, B - r)];
    [p addCurveToPoint:CGPointMake(W - r, B) controlPoint1:CGPointMake(W, B - r * (1 - k)) controlPoint2:CGPointMake(W - r * (1 - k), B)];
    [p addQuadCurveToPoint:CGPointMake(r, B) controlPoint:CGPointMake(W / 2, H + sag)];
    [p addCurveToPoint:CGPointMake(0, B - r) controlPoint1:CGPointMake(r * (1 - k), B) controlPoint2:CGPointMake(0, B - r * (1 - k))];
    [p addLineToPoint:CGPointMake(0, r)];
    [p addCurveToPoint:CGPointMake(r, 0) controlPoint1:CGPointMake(0, r * (1 - k)) controlPoint2:CGPointMake(r * (1 - k), 0)];
    [p closePath];
    return p;
}
// 给容器加: 玻璃遮罩 + 外阴影 + 高光描边
static CAShapeLayer *WCGShape(UIView *container, UIVisualEffectView *glass, CAShapeLayer *stroke, UIBezierPath *p) {
    CAShapeLayer *m = [CAShapeLayer layer]; m.path = p.CGPath;
    glass.layer.mask = m;
    container.layer.shadowPath = p.CGPath;
    container.layer.shadowColor = [UIColor blackColor].CGColor;
    container.layer.shadowOpacity = 0.16;
    container.layer.shadowRadius = 14;
    container.layer.shadowOffset = CGSizeMake(0, 6);
    if (!stroke) {
        stroke = [CAShapeLayer layer];
        stroke.fillColor = nil; stroke.lineWidth = 1;
        stroke.strokeColor = [UIColor colorWithWhite:1 alpha:0.55].CGColor;
    }
    stroke.path = p.CGPath;
    stroke.frame = container.bounds;
    [container.layer addSublayer:stroke]; // 始终置顶
    return stroke;
}

#pragma mark - Avatar (系统图标 / 微信头像 / 自选图片)

static NSString *const kAvatarChanged = @"WCGAvatarChanged";
static NSString *WCGCacheFile(NSString *n) {
    NSString *d = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject;
    return [d stringByAppendingPathComponent:n];
}
static UIImage *WCGCircle(UIImage *src, CGFloat d) {
    UIGraphicsImageRendererFormat *fm = [UIGraphicsImageRendererFormat preferredFormat];
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(d, d) format:fm];
    return [r imageWithActions:^(UIGraphicsImageRendererContext *c) {
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(0, 0, d, d)] addClip];
        CGFloat sc = MAX(d / src.size.width, d / src.size.height);
        CGSize ds = CGSizeMake(src.size.width * sc, src.size.height * sc);
        [src drawInRect:CGRectMake((d - ds.width) / 2, (d - ds.height) / 2, ds.width, ds.height)];
    }];
}
// 返回 nil 表示使用系统图标
static UIImage *WCGCenterImage(void) {
    NSInteger m = [[NSUserDefaults standardUserDefaults] integerForKey:@"WCG_avatar"];
    NSString *f = m == 1 ? WCGCacheFile(@"wcg_wx.png") : (m == 2 ? WCGCacheFile(@"wcg_custom.png") : nil);
    UIImage *i = f ? [UIImage imageWithContentsOfFile:f] : nil;
    return i ? [WCGCircle(i, 40) imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal] : nil;
}
// 从微信内部取当前登录账号头像地址并缓存(类名/字段若 8.0.80 有变化则失败,可改用"自选图片")
static void WCGFetchWeChatAvatar(void) {
    static BOOL busy; if (busy) return; busy = YES;
    NSString *url = nil;
    @try {
        id center = ((id (*)(Class, SEL))objc_msgSend)(NSClassFromString(@"MMServiceCenter"), NSSelectorFromString(@"defaultCenter"));
        id mgr = ((id (*)(id, SEL, Class))objc_msgSend)(center, NSSelectorFromString(@"getService:"), NSClassFromString(@"CContactMgr"));
        id me = ((id (*)(id, SEL))objc_msgSend)(mgr, NSSelectorFromString(@"getSelfContact"));
        for (NSString *k in @[@"m_nsHeadHDImgUrl", @"m_nsHDHeadImgUrl", @"m_nsHeadImgUrl", @"m_nsHeadImgUrl2"]) {
            @try { id v = [me valueForKey:k]; if ([v isKindOfClass:[NSString class]] && [v length]) { url = v; break; } } @catch (...) {}
        }
    } @catch (...) {}
    if (!url) { busy = NO; return; }
    url = [url stringByReplacingOccurrencesOfString:@"http://" withString:@"https://"];
    NSURL *u = [NSURL URLWithString:url];
    if (!u) { busy = NO; return; }
    [[[NSURLSession sharedSession] dataTaskWithURL:u completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
        UIImage *img = d ? [UIImage imageWithData:d] : nil;
        if (img) {
            [UIImagePNGRepresentation(img) writeToFile:WCGCacheFile(@"wcg_wx.png") atomically:YES];
            dispatch_async(dispatch_get_main_queue(), ^{ [[NSNotificationCenter defaultCenter] postNotificationName:kAvatarChanged object:nil]; });
        }
        busy = NO;
    }] resume];
}

#pragma mark - Panel items  (title / SF Symbol / action)
// action: "tab:N" 切换底栏; "dark" 切换深浅色; "prefs" 插件设置; 其它为 weixin:// 链接
// 其中带 (?) 的链接未在 8.0.80 上验证, 不生效时在这里改即可

static NSArray<NSDictionary *> *WCGItems(void) {
    return @[
        @{@"t":@"扫一扫", @"i":@"viewfinder",          @"a":@"weixin://dl/scan"},
        @{@"t":@"朋友圈", @"i":@"camera.aperture",     @"a":@"weixin://dl/moments"},
        @{@"t":@"收藏",   @"i":@"archivebox",          @"a":@"weixin://dl/favorites"},
        @{@"t":@"添加朋友", @"i":@"person.badge.plus", @"a":@"weixin://dl/add"},
        @{@"t":@"设置",   @"i":@"gearshape",           @"a":@"weixin://dl/settings"},
        @{@"t":@"钱包",   @"i":@"wallet.pass",         @"a":@"weixin://dl/wallet"},      // (?)
        @{@"t":@"视频号", @"i":@"play.circle",         @"a":@"weixin://dl/channels"},
        @{@"t":@"表情",   @"i":@"face.smiling",        @"a":@"weixin://dl/stickers"},
        @{@"t":@"公众号", @"i":@"newspaper",           @"a":@"weixin://dl/officialaccounts"},
        @{@"t":@"我的资料", @"i":@"person.crop.square", @"a":@"weixin://dl/profile"},
        @{@"t":@"深色模式", @"i":@"moon.circle",       @"a":@"dark"},
        @{@"t":@"玻璃设置", @"i":@"slider.horizontal.3", @"a":@"prefs"},
        @{@"t":@"微信",   @"i":@"bubble.left.and.bubble.right", @"a":@"tab:0"},
        @{@"t":@"通讯录", @"i":@"person.2",            @"a":@"tab:1"},
        @{@"t":@"发现",   @"i":@"safari",              @"a":@"tab:2"},
    ];
}

#pragma mark - Panel

@interface WCGPanel : UIView <UIScrollViewDelegate>
@property (nonatomic, strong) UIView *card;
@property (nonatomic, strong) UIVisualEffectView *glass;
@property (nonatomic, strong) CAShapeLayer *stroke;
@property (nonatomic, strong) UIScrollView *scroll;
@property (nonatomic, strong) UIPageControl *dots;
@property (nonatomic, copy) void (^onPick)(NSDictionary *item);
@property (nonatomic, copy) void (^onClose)(void);
- (instancetype)initWithFrame:(CGRect)f cardFrame:(CGRect)cf;
- (void)show;
- (void)hide:(void (^)(void))done;
@end

@implementation WCGPanel
- (instancetype)initWithFrame:(CGRect)f cardFrame:(CGRect)cf {
    if ((self = [super initWithFrame:f])) {
        UIControl *bg = [[UIControl alloc] initWithFrame:self.bounds];
        bg.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [bg addTarget:self action:@selector(tapBg) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:bg];

        _card = [[UIView alloc] initWithFrame:cf];
        [self addSubview:_card];
        _glass = WCGMakeGlass(0);
        _glass.frame = _card.bounds;
        [_card addSubview:_glass];
        _stroke = WCGShape(_card, _glass, _stroke, WCGCardPath(cf.size));
        // 弧线底边会让动画从底部中心展开
        _card.layer.anchorPoint = CGPointMake(0.5, 1);
        _card.layer.position = CGPointMake(CGRectGetMidX(cf), CGRectGetMaxY(cf));

        CGFloat w = cf.size.width, rowH = 78, cols = 5;
        NSArray *items = WCGItems();
        NSInteger perPage = 15, pages = (items.count + perPage - 1) / perPage;
        _scroll = [[UIScrollView alloc] initWithFrame:CGRectMake(0, 12, w, rowH * 3)];
        _scroll.pagingEnabled = YES;
        _scroll.showsHorizontalScrollIndicator = NO;
        _scroll.delegate = self;
        _scroll.contentSize = CGSizeMake(w * pages, rowH * 3);
        [_glass.contentView addSubview:_scroll];

        CGFloat cw = w / cols;
        for (NSInteger idx = 0; idx < (NSInteger)items.count; idx++) {
            NSDictionary *it = items[idx];
            NSInteger p = idx / perPage, k = idx % perPage;
            CGRect fr = CGRectMake(p * w + (k % 5) * cw, (k / 5) * rowH, cw, rowH);
            UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
            b.frame = fr; b.tag = idx;
            UIView *circle = [[UIView alloc] initWithFrame:CGRectMake((cw - 42) / 2, 0, 42, 42)];
            circle.layer.cornerRadius = 21;
            circle.userInteractionEnabled = NO;
            circle.backgroundColor = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *t) {
                return t.userInterfaceStyle == UIUserInterfaceStyleDark ? [UIColor colorWithWhite:1 alpha:0.14] : [UIColor colorWithWhite:1 alpha:0.7];
            }];
            circle.layer.shadowColor = [UIColor blackColor].CGColor;
            circle.layer.shadowOpacity = 0.08; circle.layer.shadowRadius = 4; circle.layer.shadowOffset = CGSizeMake(0, 2);
            UIImageView *iv = [[UIImageView alloc] initWithImage:WCGSym(it[@"i"], 20)];
            iv.tintColor = [UIColor labelColor];
            iv.contentMode = UIViewContentModeCenter;
            iv.frame = circle.bounds;
            [circle addSubview:iv];
            [b addSubview:circle];
            UILabel *l = [[UILabel alloc] initWithFrame:CGRectMake(0, 50, cw, 14)];
            l.text = it[@"t"]; l.font = [UIFont systemFontOfSize:11];
            l.textColor = [UIColor secondaryLabelColor];
            l.textAlignment = NSTextAlignmentCenter;
            l.userInteractionEnabled = NO;
            [b addSubview:l];
            [b addTarget:self action:@selector(pick:) forControlEvents:UIControlEventTouchUpInside];
            [_scroll addSubview:b];
        }
        _dots = [[UIPageControl alloc] initWithFrame:CGRectMake(0, cf.size.height - 13 - 8, w, 16)];
        _dots.numberOfPages = pages;
        _dots.hidesForSinglePage = YES;
        _dots.userInteractionEnabled = NO;
        _dots.currentPageIndicatorTintColor = [UIColor labelColor];
        _dots.pageIndicatorTintColor = [UIColor tertiaryLabelColor];
        [_glass.contentView addSubview:_dots];
    }
    return self;
}
- (void)tapBg { if (self.onClose) self.onClose(); }
- (void)pick:(UIButton *)b {
    NSArray *items = WCGItems();
    if (b.tag < (NSInteger)items.count && self.onPick) self.onPick(items[b.tag]);
}
- (void)scrollViewDidScroll:(UIScrollView *)s {
    self.dots.currentPage = (NSInteger)llround(s.contentOffset.x / MAX(s.bounds.size.width, 1));
}
- (void)show {
    self.card.alpha = 0;
    self.card.transform = CGAffineTransformMakeScale(0.7, 0.7);
    [UIView animateWithDuration:0.5 delay:0 usingSpringWithDamping:0.78 initialSpringVelocity:0.6 options:UIViewAnimationOptionAllowUserInteraction animations:^{
        self.card.alpha = 1; self.card.transform = CGAffineTransformIdentity;
    } completion:nil];
}
- (void)hide:(void (^)(void))done {
    [UIView animateWithDuration:0.22 animations:^{
        self.card.alpha = 0; self.card.transform = CGAffineTransformMakeScale(0.85, 0.85);
    } completion:^(BOOL f) { if (done) done(); }];
}
@end

#pragma mark - Bar

@interface WCGBar : UIView
@property (nonatomic, strong) UIVisualEffectView *glass;
@property (nonatomic, strong) CAShapeLayer *stroke;
@property (nonatomic, strong) UIView *pill;
@property (nonatomic, strong) NSMutableArray<UIButton *> *slotBtns;
@property (nonatomic, strong) UIImageView *xBadge;
@property (nonatomic) NSInteger tabCount, centerSlot, selectedTab;
@property (nonatomic) BOOL panelOpen;
@property (nonatomic, copy) void (^onTab)(NSInteger);
@property (nonatomic, copy) void (^onCenter)(void);
@property (nonatomic, copy) void (^onLong)(void);
- (void)configureWithIcons:(NSArray<UIImage *> *)icons;
- (void)setSelectedTab:(NSInteger)i animated:(BOOL)a;
- (void)setPanelOpen:(BOOL)open;
- (void)refreshCenter;
@end

@implementation WCGBar
- (NSInteger)slotForTab:(NSInteger)i { return i < self.centerSlot ? i : i + 1; }
- (void)configureWithIcons:(NSArray<UIImage *> *)icons {
    [self.glass removeFromSuperview];
    self.glass = WCGMakeGlass(0);
    [self addSubview:self.glass];
    self.tabCount = icons.count;
    self.centerSlot = icons.count / 2;
    self.slotBtns = [NSMutableArray array];

    self.pill = [[UIView alloc] init];
    self.pill.backgroundColor = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *t) {
        return t.userInterfaceStyle == UIUserInterfaceStyleDark ? [UIColor colorWithWhite:1 alpha:0.28] : [UIColor colorWithRed:0.31 green:0.29 blue:0.31 alpha:1];
    }];
    self.pill.layer.cornerCurve = kCACornerCurveContinuous;
    [self.glass.contentView addSubview:self.pill];

    NSInteger slots = icons.count + 1;
    for (NSInteger s = 0; s < slots; s++) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        if (s == self.centerSlot) {
            b.tag = 99;
            [b addTarget:self action:@selector(centerTap) forControlEvents:UIControlEventTouchUpInside];
            [b addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(centerLong:)]];
        } else {
            NSInteger tab = s < self.centerSlot ? s : s - 1;
            [b setImage:[icons[tab] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate] forState:UIControlStateNormal];
            b.tag = 100 + tab;
            [b addTarget:self action:@selector(tabTap:) forControlEvents:UIControlEventTouchUpInside];
        }
        [self.glass.contentView addSubview:b];
        [self.slotBtns addObject:b];
    }
    self.xBadge = [[UIImageView alloc] initWithImage:WCGSym(@"xmark.circle.fill", 18)];
    self.xBadge.tintColor = [UIColor labelColor];
    self.xBadge.alpha = 0;
    [self.glass.contentView addSubview:self.xBadge];
    [self refreshCenter];
    [self setNeedsLayout];
    [self setSelectedTab:self.selectedTab animated:NO];
}
- (void)refreshCenter {
    UIButton *c = nil;
    for (UIButton *b in self.slotBtns) if (b.tag == 99) c = b;
    if (!c) return;
    UIImage *av = WCGCenterImage();
    if (av) {
        [c setImage:av forState:UIControlStateNormal];
        c.tintColor = nil;
    } else {
        [c setImage:[WCGSym(@"person.crop.circle.fill", 36) imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate] forState:UIControlStateNormal];
        c.tintColor = [UIColor secondaryLabelColor];
    }
}
- (CGRect)slotRect:(NSInteger)slot {
    CGFloat w = self.bounds.size.width / (self.tabCount + 1);
    return CGRectMake(slot * w, 2, w, self.bounds.size.height - 2);   // 视频中 5 个槽正好铺满整条
}
- (CGRect)pillRectForTab:(NSInteger)t {
    CGRect s = [self slotRect:[self slotForTab:t]];
    CGFloat sc = self.bounds.size.height / 58.0;
    CGFloat pw = MIN(46 * sc, s.size.width - 8), ph = self.bounds.size.height - 14 * sc;
    return CGRectMake(CGRectGetMidX(s) - pw / 2, (self.bounds.size.height - ph) / 2 + 1, pw, ph);
}
- (void)layoutSubviews {
    [super layoutSubviews];
    self.glass.frame = self.bounds;
    _stroke = WCGShape(self, self.glass, _stroke, WCGBarPath(self.bounds));
    for (NSUInteger i = 0; i < self.slotBtns.count; i++) self.slotBtns[i].frame = [self slotRect:i];
    CGRect pr = [self pillRectForTab:self.selectedTab];
    self.pill.frame = pr;
    self.pill.layer.cornerRadius = MIN(17 * self.bounds.size.height / 58.0, pr.size.height / 2);
    CGRect c = [self slotRect:self.centerSlot];
    self.xBadge.frame = CGRectMake(CGRectGetMidX(c) + 8, CGRectGetMidY(c) - 22, 18, 18);
    [self refreshTints];
}
- (void)refreshTints {
    for (UIButton *b in self.slotBtns) {
        if (b.tag >= 100 && b.tag < 200) {
            BOOL sel = (b.tag - 100) == self.selectedTab;
            b.tintColor = sel ? [UIColor whiteColor] : [UIColor labelColor];
        }
    }
}
- (void)setSelectedTab:(NSInteger)i animated:(BOOL)a {
    _selectedTab = i;
    CGRect target = [self pillRectForTab:i];
    void (^apply)(void) = ^{ self.pill.frame = target; [self refreshTints]; };
    if (a && !CGRectIsEmpty(self.bounds)) {
        [UIView animateWithDuration:0.5 delay:0 usingSpringWithDamping:0.72 initialSpringVelocity:0.5 options:UIViewAnimationOptionAllowUserInteraction animations:apply completion:nil];
    } else apply();
}
- (void)setPanelOpen:(BOOL)open {
    _panelOpen = open;
    [UIView animateWithDuration:0.25 animations:^{ self.xBadge.alpha = open ? 1 : 0; }];
}
- (void)tabTap:(UIButton *)b {
    NSInteger t = b.tag - 100;
    [self setSelectedTab:t animated:YES];
    if (self.onTab) self.onTab(t);
}
- (void)centerTap { if (self.onCenter) self.onCenter(); }
- (void)centerLong:(UILongPressGestureRecognizer *)g { if (g.state == UIGestureRecognizerStateBegan && self.onLong) self.onLong(); }
@end

#pragma mark - Settings page

@interface WCGSettingsVC : UITableViewController <UIImagePickerControllerDelegate, UINavigationControllerDelegate>
@end

@implementation WCGSettingsVC {
    NSArray<NSArray *> *_rows;
}
- (instancetype)init { return [super initWithStyle:UITableViewStyleInsetGrouped]; }
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"液态玻璃";
    _rows = @[
        @[ @{@"t":@"启用液态玻璃底栏", @"k":@"WCG_on", @"type":@"sw", @"d":@YES},
           @{@"t":@"启用弹出面板(点中间头像)", @"k":@"WCG_panel", @"type":@"sw", @"d":@YES},
           @{@"t":@"使用系统液态玻璃(iOS 26)", @"k":@"WCG_glass", @"type":@"sw", @"d":@YES},
           @{@"t":@"设置/插件管理页显示悬浮入口", @"k":@"WCG_pill", @"type":@"sw", @"d":@YES},
           @{@"t":@"显示加载/诊断提示", @"k":@"WCG_debug", @"type":@"sw", @"d":@YES} ],
        @[ @{@"t":@"中间图标", @"k":@"WCG_avatar", @"type":@"seg"},
           @{@"t":@"选择自选头像图片…", @"type":@"act"} ],
        @[ @{@"t":@"底栏高度", @"k":@"WCG_h", @"type":@"sl", @"min":@50, @"max":@80, @"d":@58},
           @{@"t":@"左右边距", @"k":@"WCG_m", @"type":@"sl", @"min":@6, @"max":@40, @"d":@33} ],
    ];
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)t { return _rows.count; }
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return _rows[s].count; }
- (NSString *)tableView:(UITableView *)t titleForFooterInSection:(NSInteger)s {
    if (s == 1) return @"「微信头像」读取当前登录账号头像;若取不到,请改用「自选图片」。";
    if (s == 2) return @"修改后立即生效。关闭总开关即可恢复微信原版底栏。";
    return nil;
}
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)ip {
    NSDictionary *r = _rows[ip.section][ip.row];
    UITableViewCell *c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
    c.textLabel.text = r[@"t"];
    c.selectionStyle = UITableViewCellSelectionStyleNone;
    NSString *k = r[@"k"];
    if ([r[@"type"] isEqual:@"seg"]) {
        UISegmentedControl *sg = [[UISegmentedControl alloc] initWithItems:@[@"系统图标", @"微信头像", @"自选图片"]];
        sg.frame = CGRectMake(0, 0, 220, 30);
        sg.selectedSegmentIndex = [[NSUserDefaults standardUserDefaults] integerForKey:k];
        [sg addAction:[UIAction actionWithHandler:^(UIAction *a) {
            [[NSUserDefaults standardUserDefaults] setInteger:sg.selectedSegmentIndex forKey:k];
            if (sg.selectedSegmentIndex == 1) WCGFetchWeChatAvatar();
            [[NSNotificationCenter defaultCenter] postNotificationName:kAvatarChanged object:nil];
        }] forControlEvents:UIControlEventValueChanged];
        c.accessoryView = sg;
    } else if ([r[@"type"] isEqual:@"act"]) {
        c.textLabel.textColor = c.tintColor;
        c.selectionStyle = UITableViewCellSelectionStyleDefault;
    } else if ([r[@"type"] isEqual:@"sw"]) {
        UISwitch *s = [[UISwitch alloc] init];
        s.on = WCGBool(k, [r[@"d"] boolValue]);
        [s addAction:[UIAction actionWithHandler:^(UIAction *a) {
            [[NSUserDefaults standardUserDefaults] setBool:s.on forKey:k];
            [[NSNotificationCenter defaultCenter] postNotificationName:kChanged object:nil];
        }] forControlEvents:UIControlEventValueChanged];
        c.accessoryView = s;
    } else {
        UISlider *s = [[UISlider alloc] initWithFrame:CGRectMake(0, 0, 150, 30)];
        s.minimumValue = [r[@"min"] floatValue]; s.maximumValue = [r[@"max"] floatValue];
        s.value = WCGFloat(k, [r[@"d"] doubleValue]);
        [s addAction:[UIAction actionWithHandler:^(UIAction *a) {
            [[NSUserDefaults standardUserDefaults] setDouble:s.value forKey:k];
            [[NSNotificationCenter defaultCenter] postNotificationName:kChanged object:nil];
        }] forControlEvents:UIControlEventValueChanged];
        c.accessoryView = s;
    }
    return c;
}
- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [t deselectRowAtIndexPath:ip animated:YES];
    if ([_rows[ip.section][ip.row][@"type"] isEqual:@"act"]) {
        UIImagePickerController *p = [[UIImagePickerController alloc] init];
        p.sourceType = UIImagePickerControllerSourceTypePhotoLibrary;
        p.delegate = self;
        [self presentViewController:p animated:YES completion:nil];
    }
}
- (void)imagePickerController:(UIImagePickerController *)p didFinishPickingMediaWithInfo:(NSDictionary<UIImagePickerControllerInfoKey, id> *)info {
    UIImage *img = info[UIImagePickerControllerOriginalImage];
    [p dismissViewControllerAnimated:YES completion:nil];
    if (!img) return;
    [UIImagePNGRepresentation(WCGCircle(img, 160)) writeToFile:WCGCacheFile(@"wcg_custom.png") atomically:YES];
    [[NSUserDefaults standardUserDefaults] setInteger:2 forKey:@"WCG_avatar"];
    [[NSNotificationCenter defaultCenter] postNotificationName:kAvatarChanged object:nil];
    [self.tableView reloadData];
}
- (void)imagePickerControllerDidCancel:(UIImagePickerController *)p { [p dismissViewControllerAnimated:YES completion:nil]; }
@end

#pragma mark - Tab controller glue

static const void *kBarKey = &kBarKey;
static const void *kPanelKey = &kPanelKey;
static __weak UITabBarController *gTBC;
static BOOL gTabFound = NO;

static BOOL WCGIsMain(UITabBarController *t) {
    return [t isKindOfClass:[UITabBarController class]] && t.viewControllers.count >= 3;
}

static void WCGPushSettings(UITabBarController *t) {
    UIViewController *sel = t.selectedViewController;
    UINavigationController *nav = [sel isKindOfClass:[UINavigationController class]] ? (id)sel : sel.navigationController;
    WCGSettingsVC *vc = [[WCGSettingsVC alloc] init];
    vc.hidesBottomBarWhenPushed = YES;
    if (nav) [nav pushViewController:vc animated:YES];
    else [t presentViewController:[[UINavigationController alloc] initWithRootViewController:vc] animated:YES completion:nil];
}

static void WCGClosePanel(UITabBarController *t, BOOL animated) {
    WCGPanel *p = objc_getAssociatedObject(t, kPanelKey);
    WCGBar *bar = objc_getAssociatedObject(t, kBarKey);
    if (!p) return;
    objc_setAssociatedObject(t, kPanelKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    bar.panelOpen = NO;
    if (animated) [p hide:^{ [p removeFromSuperview]; }]; else [p removeFromSuperview];
}

static void WCGOpenPanel(UITabBarController *t) {
    WCGBar *bar = objc_getAssociatedObject(t, kBarKey);
    if (!bar || !WCGBool(@"WCG_panel", YES)) return;
    if (objc_getAssociatedObject(t, kPanelKey)) { WCGClosePanel(t, YES); return; }
    CGFloat ch = 256;   // 视频实测: 面板底边中点正好贴在底栏顶边弧线上方
    CGRect cf = CGRectMake(bar.frame.origin.x + 5, bar.frame.origin.y - ch, bar.frame.size.width - 10, ch);
    WCGPanel *p = [[WCGPanel alloc] initWithFrame:t.view.bounds cardFrame:cf];
    p.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    __weak UITabBarController *wt = t;
    p.onClose = ^{ if (wt) WCGClosePanel(wt, YES); };
    p.onPick = ^(NSDictionary *it) {
        UITabBarController *tt = wt; if (!tt) return;
        NSString *a = it[@"a"];
        WCGClosePanel(tt, YES);
        if ([a hasPrefix:@"tab:"]) {
            NSInteger i = [[a substringFromIndex:4] integerValue];
            if (i < (NSInteger)tt.viewControllers.count) tt.selectedIndex = i;
        } else if ([a isEqual:@"dark"]) {
            NSInteger s = ([[NSUserDefaults standardUserDefaults] integerForKey:@"WCG_style"] + 1) % 3; // 系统/深/浅
            [[NSUserDefaults standardUserDefaults] setInteger:s forKey:@"WCG_style"];
            [[NSNotificationCenter defaultCenter] postNotificationName:kChanged object:nil];
        } else if ([a isEqual:@"prefs"]) {
            WCGPushSettings(tt);
        } else {
            NSURL *u = [NSURL URLWithString:a];
            if (u) [[UIApplication sharedApplication] openURL:u options:@{} completionHandler:nil];
        }
    };
    [t.view insertSubview:p belowSubview:bar];
    objc_setAssociatedObject(t, kPanelKey, p, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    bar.panelOpen = YES;
    [p show];
}

static BOOL WCGShouldShow(UITabBarController *t) {
    UIViewController *sel = t.selectedViewController;
    if ([sel isKindOfClass:[UINavigationController class]]) {
        UINavigationController *n = (id)sel;
        if (n.viewControllers.count > 1 && n.topViewController.hidesBottomBarWhenPushed) return NO;
    }
    return YES;
}

static void WCGRefresh(UITabBarController *t, BOOL anim) {
    gTBC = t; gTabFound = YES;
    WCGBar *bar = objc_getAssociatedObject(t, kBarKey);
    if (!WCGBool(@"WCG_on", YES)) {
        WCGClosePanel(t, NO);
        if (bar) { [bar removeFromSuperview]; objc_setAssociatedObject(t, kBarKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        t.tabBar.alpha = 1; t.tabBar.userInteractionEnabled = YES;
        for (UIView *v in t.view.subviews) if ([NSStringFromClass([v class]) containsString:@"TabBar"]) { v.alpha = 1; v.userInteractionEnabled = YES; }
        return;
    }
    NSInteger n = t.viewControllers.count;
    if (!bar || bar.tabCount != n) {
        [bar removeFromSuperview];
        bar = [[WCGBar alloc] initWithFrame:CGRectZero];
        NSArray *sf = @[@"bubble.left.and.bubble.right", @"person.2", @"safari", @"person"];
        NSMutableArray *icons = [NSMutableArray array];
        for (NSInteger i = 0; i < n; i++) {
            UIImage *img = (n == 4) ? WCGSym(sf[i], 22) : nil;
            if (!img) img = t.viewControllers[i].tabBarItem.image ?: WCGSym(@"circle", 22);
            [icons addObject:img];
        }
        __weak UITabBarController *wt = t;
        [bar configureWithIcons:icons];
        bar.onTab = ^(NSInteger i) { UITabBarController *tt = wt; if (!tt) return; WCGClosePanel(tt, YES); tt.selectedIndex = i; };
        bar.onCenter = ^{ if (wt) WCGOpenPanel(wt); };
        bar.onLong = ^{ if (wt) { WCGClosePanel(wt, NO); WCGPushSettings(wt); } };
        [t.view addSubview:bar];
        objc_setAssociatedObject(t, kBarKey, bar, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    t.tabBar.alpha = 0; t.tabBar.userInteractionEnabled = NO;
    for (UIView *v in t.view.subviews) {
        if (v != bar && [NSStringFromClass([v class]) containsString:@"TabBar"]) { v.alpha = 0; v.userInteractionEnabled = NO; }
    }
    CGFloat m = WCGFloat(@"WCG_m", 33), h = WCGFloat(@"WCG_h", 58);
    CGFloat W = t.view.bounds.size.width, H = t.view.bounds.size.height;
    CGFloat bottom = MAX(t.view.safeAreaInsets.bottom - 7, 10);
    bar.frame = CGRectMake(m, H - h - bottom, W - 2 * m, h);
    [t.view bringSubviewToFront:bar];
    [bar setSelectedTab:t.selectedIndex animated:anim];

    if ([[NSUserDefaults standardUserDefaults] integerForKey:@"WCG_avatar"] == 1) {
        static BOOL once; if (!once) { once = YES; WCGFetchWeChatAvatar(); }
    }
    NSInteger st = [[NSUserDefaults standardUserDefaults] integerForKey:@"WCG_style"];
    t.view.window.overrideUserInterfaceStyle = st == 1 ? UIUserInterfaceStyleDark : (st == 2 ? UIUserInterfaceStyleLight : UIUserInterfaceStyleUnspecified);

    BOOL show = WCGShouldShow(t);
    if (!show) WCGClosePanel(t, NO);
    bar.userInteractionEnabled = show;
    void (^f)(void) = ^{ bar.alpha = show ? 1 : 0; bar.transform = show ? CGAffineTransformIdentity : CGAffineTransformMakeTranslation(0, 40); };
    if (anim) [UIView animateWithDuration:0.28 animations:f]; else f();
}

%hook UITabBarController
- (void)viewDidLayoutSubviews { %orig; if (WCGIsMain(self)) WCGRefresh(self, NO); }
- (void)setSelectedIndex:(NSUInteger)i { %orig; if (WCGIsMain(self)) WCGRefresh(self, YES); }
%end

%hook UIViewController
- (void)viewWillAppear:(BOOL)a {
    %orig;
    if ([self isKindOfClass:[UINavigationController class]] || [self isKindOfClass:[UITabBarController class]]) return;
    UITabBarController *t = self.tabBarController;
    if (t && self.navigationController.topViewController == self && WCGIsMain(t)) WCGRefresh(t, a);
}
%end

#pragma mark - 诊断提示 / 入口

static __weak UIViewController *gPrimaryVC;   // 主入口成功的页面
static UIView *gPill;
static const void *kAddedKey = &kAddedKey;

static UIWindow *WCGKeyWindow(void) {
    for (UIScene *sc in [UIApplication sharedApplication].connectedScenes) {
        if (![sc isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *w in ((UIWindowScene *)sc).windows) if (w.isKeyWindow) return w;
    }
    return [UIApplication sharedApplication].windows.firstObject;
}
static void WCGToast(NSString *msg) {
    UIWindow *w = WCGKeyWindow(); if (!w) return;
    UILabel *l = [[UILabel alloc] init];
    l.numberOfLines = 0; l.text = msg; l.textAlignment = NSTextAlignmentCenter;
    l.font = [UIFont systemFontOfSize:13 weight:UIFontWeightMedium]; l.textColor = [UIColor whiteColor];
    l.backgroundColor = [UIColor colorWithWhite:0 alpha:0.78];
    l.layer.cornerRadius = 14; l.clipsToBounds = YES;
    CGSize sz = [l sizeThatFits:CGSizeMake(w.bounds.size.width - 80, 300)];
    l.frame = CGRectMake((w.bounds.size.width - sz.width - 28) / 2, w.safeAreaInsets.top + 10, sz.width + 28, sz.height + 18);
    [w addSubview:l];
    [UIView animateWithDuration:0.4 delay:5 options:0 animations:^{ l.alpha = 0; } completion:^(BOOL f) { [l removeFromSuperview]; }];
}

// ---- 找底栏控制器(不依赖类名/hook 是否被调用) ----
static UITabBarController *WCGFindTab(UIViewController *vc, int d) {
    if (!vc || d > 6) return nil;
    if (WCGIsMain((UITabBarController *)vc)) return (UITabBarController *)vc;
    for (UIViewController *c in vc.childViewControllers) { UITabBarController *r = WCGFindTab(c, d + 1); if (r) return r; }
    return vc.presentedViewController ? WCGFindTab(vc.presentedViewController, d + 1) : nil;
}
static UITabBarController *WCGFindTabAnywhere(void) {
    for (UIScene *sc in [UIApplication sharedApplication].connectedScenes) {
        if (![sc isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *w in ((UIWindowScene *)sc).windows) {
            UITabBarController *t = WCGFindTab(w.rootViewController, 0);
            if (t) return t;
        }
    }
    return nil;
}
static void WCGTick(void) {
    if (!WCGBool(@"WCG_on", YES)) return;
    UITabBarController *t = WCGFindTabAnywhere();
    if (!t) return;
    WCGBar *bar = objc_getAssociatedObject(t, kBarKey);
    BOOL show = WCGShouldShow(t);
    BOOL need = !bar || !bar.superview || bar.tabCount != (NSInteger)t.viewControllers.count
        || bar.selectedTab != (NSInteger)t.selectedIndex || ((bar.alpha > 0.5) != show) || t.tabBar.alpha > 0.01;
    if (need) WCGRefresh(t, YES);
}

// ---- 当前最上层的 UINavigationController ----
static UINavigationController *WCGTopNav(void) {
    UIViewController *v = WCGKeyWindow().rootViewController;
    UINavigationController *nav = nil;
    for (int i = 0; i < 12 && v; i++) {
        if (v.presentedViewController) { v = v.presentedViewController; continue; }
        if ([v isKindOfClass:[UITabBarController class]]) { v = ((UITabBarController *)v).selectedViewController; continue; }
        if ([v isKindOfClass:[UINavigationController class]]) {
            nav = (UINavigationController *)v;
            UIViewController *t = nav.topViewController;
            if (t.presentedViewController) { v = t.presentedViewController; continue; }
            break;
        }
        if (v.childViewControllers.count) { v = v.childViewControllers.lastObject; continue; }
        break;
    }
    return nav;
}
static void WCGOpenPluginSettings(void) {
    UINavigationController *nav = WCGTopNav();
    if (!nav || [nav.topViewController isKindOfClass:[WCGSettingsVC class]]) return;
    [nav pushViewController:[[WCGSettingsVC alloc] init] animated:YES];
}

// ---- 悬浮入口(设置页 / 插件管理页都显示, 不依赖微信表格内部实现) ----
@interface WCGHelper : NSObject
@end
@implementation WCGHelper
+ (void)tap { WCGOpenPluginSettings(); }
+ (void)pan:(UIPanGestureRecognizer *)g {
    UIView *v = g.view; CGPoint t = [g translationInView:v.superview];
    v.center = CGPointMake(v.center.x + t.x, v.center.y + t.y);
    [g setTranslation:CGPointZero inView:v.superview];
}
@end

static void WCGShowPill(UIWindow *w) {
    if (!w || !WCGBool(@"WCG_pill", YES)) return;
    if (gPill && gPill.superview == w) { [w bringSubviewToFront:gPill]; return; }
    [gPill removeFromSuperview];
    UIVisualEffectView *g = WCGMakeGlass(19);
    g.frame = CGRectMake(0, 0, 150, 38);
    UILabel *l = [[UILabel alloc] initWithFrame:g.bounds];
    l.text = @"✦ 液态玻璃设置"; l.textAlignment = NSTextAlignmentCenter;
    l.font = [UIFont systemFontOfSize:14 weight:UIFontWeightMedium]; l.textColor = [UIColor labelColor];
    [g.contentView addSubview:l];
    g.center = CGPointMake(w.bounds.size.width / 2, w.bounds.size.height - w.safeAreaInsets.bottom - 48);
    [g addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:[WCGHelper class] action:@selector(tap)]];
    [g addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:[WCGHelper class] action:@selector(pan:)]];
    [w addSubview:g];
    gPill = g;
}

// 识别页面: 1=设置  2=插件管理  (类名 / 标题 / 顶部导航文字, 三种方式)
static NSInteger WCGScan(UIView *v, UIWindow *w, int d) {
    if (d > 9 || v.hidden || v.alpha < 0.05) return 0;
    if ([v isKindOfClass:[UILabel class]]) {
        NSString *t = ((UILabel *)v).text;
        BOOL a = [t isEqualToString:@"设置"], b = [t isEqualToString:@"插件管理"];
        if (a || b) {
            CGRect r = [v convertRect:v.bounds toView:w];
            CGFloat mx = CGRectGetMidX(r), W = w.bounds.size.width;
            if (r.origin.y > 20 && r.origin.y < 130 && mx > W * 0.25 && mx < W * 0.75) return a ? 1 : 2;
        }
    }
    for (UIView *s in v.subviews) { NSInteger k = WCGScan(s, w, d + 1); if (k) return k; }
    return 0;
}
static NSInteger WCGPageKind(UIViewController *vc) {
    if ([vc isKindOfClass:[WCGSettingsVC class]]) return 0;
    NSString *cn = NSStringFromClass([vc class]);
    NSString *t = vc.title ?: vc.navigationItem.title;
    if ([cn isEqualToString:@"NewSettingViewController"] || [t isEqualToString:@"设置"]) return 1;
    if ([t containsString:@"插件管理"] || [cn containsString:@"PluginManage"] || [cn containsString:@"PluginMgr"]) return 2;
    UIWindow *w = vc.view.window;
    return w ? WCGScan(w, w, 0) : 0;
}

// ---- 表格行入口(走微信自己的 WCTableViewManager, 自动适配方法签名) ----
static id WCGMakeCell(SEL action, id target, NSString *title) {
    Class cm = NSClassFromString(@"WCTableViewNormalCellManager");
    if (!cm) return nil;
    unsigned n = 0; Method *ms = class_copyMethodList(object_getClass(cm), &n);
    NSString *best = nil;
    for (unsigned i = 0; i < n; i++) {
        NSString *nm = NSStringFromSelector(method_getName(ms[i]));
        if ([nm hasPrefix:@"normalCellForSel:target:title:"] && (!best || nm.length < best.length)) best = nm;
    }
    free(ms);
    if (!best) return nil;
    SEL sel = NSSelectorFromString(best);
    NSMethodSignature *sig = [cm methodSignatureForSelector:sel];
    if (!sig) return nil;
    NSInvocation *inv = [NSInvocation invocationWithMethodSignature:sig];
    inv.target = cm; inv.selector = sel;
    [inv setArgument:&action atIndex:2];
    [inv setArgument:&target atIndex:3];
    [inv setArgument:&title atIndex:4];
    NSArray *parts = [best componentsSeparatedByString:@":"];
    for (NSUInteger j = 3; j + 1 < parts.count; j++) {
        NSString *label = parts[j];
        const char *enc = [sig getArgumentTypeAtIndex:j + 2];
        if (enc[0] == '@') { id v = [label isEqualToString:@"rightValue"] ? @"" : nil; [inv setArgument:&v atIndex:j + 2]; }
        else {
            NSUInteger sz = 0; NSGetSizeAndAlignment(enc, &sz, NULL);
            void *buf = calloc(1, MAX(sz, 8));
            if ([label hasPrefix:@"accessoryType"]) *(char *)buf = 1;
            [inv setArgument:buf atIndex:j + 2]; free(buf);
        }
    }
    [inv invoke];
    __unsafe_unretained id r = nil;
    [inv getReturnValue:&r];
    return r;
}
static BOOL WCGAddEntryViaManager(id vc, BOOL force) {
    if (!force && objc_getAssociatedObject(vc, kAddedKey)) return NO;
    Ivar iv = class_getInstanceVariable([vc class], "m_tableViewInfo");
    id info = iv ? object_getIvar(vc, iv) : nil;
    Class secC = NSClassFromString(@"WCTableViewSectionManager");
    if (!info || !secC) return NO;
    SEL act = NSSelectorFromString(@"wcg_openSettings");
    if (![vc respondsToSelector:act]) {
        IMP imp = imp_implementationWithBlock(^(id s) {
            UINavigationController *nv = ((UIViewController *)s).navigationController;
            if (nv) [nv pushViewController:[[WCGSettingsVC alloc] init] animated:YES];
        });
        class_addMethod([vc class], act, imp, "v@:");
    }
    id sec = ((id (*)(Class, SEL))objc_msgSend)(secC, NSSelectorFromString(@"defaultSection"));
    id cell = WCGMakeCell(act, vc, @"液态玻璃");
    if (!sec || !cell) return NO;
    ((void (*)(id, SEL, id))objc_msgSend)(sec, NSSelectorFromString(@"addCell:"), cell);
    ((void (*)(id, SEL, id, unsigned int))objc_msgSend)(info, NSSelectorFromString(@"insertSection:At:"), sec, 0);
    id tv = ((id (*)(id, SEL))objc_msgSend)(info, NSSelectorFromString(@"getTableView"));
    if ([tv respondsToSelector:@selector(reloadData)]) [tv reloadData];
    objc_setAssociatedObject(vc, kAddedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return YES;
}

static void WCGEvaluatePage(UIViewController *vc, BOOL retry) {
    if (!vc.isViewLoaded || !vc.view.window) return;
    if ([vc isKindOfClass:[UINavigationController class]] || [vc isKindOfClass:[UITabBarController class]]) return;
    UINavigationController *nav = vc.navigationController;
    if (nav && nav.topViewController != vc) return;
    if ([vc isKindOfClass:[WCGSettingsVC class]]) { [gPill removeFromSuperview]; return; }
    NSInteger k = nav ? WCGPageKind(vc) : 0;
    if (k > 0) {
        WCGShowPill(vc.view.window);
        BOOL rowOK = (gPrimaryVC == vc) || WCGAddEntryViaManager(vc, NO);
        static int cnt;
        if (cnt < 3 && WCGBool(@"WCG_debug", YES)) {
            cnt++;
            WCGToast([NSString stringWithFormat:@"WeChatGlass 识别到「%@」页\n类:%@\n表格行入口:%@ · 悬浮入口:已显示",
                      k == 1 ? @"设置" : @"插件管理", NSStringFromClass([vc class]), rowOK ? @"成功" : @"失败"]);
        }
    } else {
        [gPill removeFromSuperview];
        if (retry) {
            __weak UIViewController *wv = vc;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.7 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                if (wv) WCGEvaluatePage(wv, NO);
            });
        }
    }
}

%hook UIViewController
- (void)viewDidAppear:(BOOL)a { %orig; WCGEvaluatePage(self, YES); }
%end

#pragma mark - Settings entry (我 > 设置 > 液态玻璃)

@interface NewSettingViewController : UIViewController
@end

%hook NewSettingViewController
- (void)reloadTableData {
    %orig;
    if (WCGAddEntryViaManager(self, YES)) gPrimaryVC = self;
}
%end

%ctor {
    [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(NSNotification *n) {
        static BOOL shown; if (shown) return; shown = YES;
        [NSTimer scheduledTimerWithTimeInterval:0.4 repeats:YES block:^(NSTimer *t) { WCGTick(); }];
        if (!WCGBool(@"WCG_debug", YES)) return;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            UIViewController *root = WCGKeyWindow().rootViewController;
            WCGToast([NSString stringWithFormat:@"WeChatGlass 已加载\n底栏接管:%@\n根控制器:%@\n长按底栏中间头像 = 打开插件设置",
                      gTabFound ? @"成功" : @"未找到", NSStringFromClass([root class])]);
        });
    }];
    [[NSNotificationCenter defaultCenter] addObserverForName:kAvatarChanged object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(NSNotification *n) {
        UITabBarController *t = gTBC;
        WCGBar *b = t ? objc_getAssociatedObject(t, kBarKey) : nil;
        [b refreshCenter];
    }];
    [[NSNotificationCenter defaultCenter] addObserverForName:kChanged object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(NSNotification *n) {
        UITabBarController *t = gTBC;
        if (!t) return;
        // 重建玻璃(切换效果类型时需要)
        WCGClosePanel(t, NO);
        WCGBar *b = objc_getAssociatedObject(t, kBarKey);
        [b removeFromSuperview];
        objc_setAssociatedObject(t, kBarKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        WCGRefresh(t, NO);
    }];
}
