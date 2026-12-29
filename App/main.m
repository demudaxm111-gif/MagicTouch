#import <AVFoundation/AVFoundation.h>
#import <QuartzCore/QuartzCore.h>
#import <UIKit/UIKit.h>
#import <math.h>
#import <stdio.h>
typedef NSUInteger U;
typedef CGPoint Pt;
typedef CGSize Sz;
typedef UIEdgeInsets Insets;
typedef dispatch_block_t Block;
#define box(x, y, w, h) CGRectMake(x, y, w, h)
#define fmt(...) [NSString stringWithFormat:__VA_ARGS__]
#define defaults [NSUserDefaults standardUserDefaults]
static UIColor *color(unsigned n, double a) {
  return [UIColor colorWithRed:((n >> 16) & 255) / 255.
                         green:((n >> 8) & 255) / 255.
                          blue:(n & 255) / 255.
                         alpha:a];
}
static void surface(UIView *v, double r, unsigned c) {
  v.backgroundColor = color(c, 1);
  v.layer.cornerRadius = r;
  v.layer.borderWidth = 1;
  v.layer.borderColor = color(0xffffff, .13).CGColor;
}
static UILabel *label(UIView *p, double size, double weight, unsigned ink) {
  UILabel *l = [UILabel new];
  l.font = [UIFont systemFontOfSize:size weight:weight];
  l.textColor = color(ink, 1);
  l.adjustsFontSizeToFitWidth = 1;
  l.minimumScaleFactor = .55;
  [p addSubview:l];
  return l;
}
static void buttonTitle(UIButton *b, NSString *s) { [b setTitle:s forState:0]; }
static UIButton *button(UIView *p, NSString *title, id target, SEL sel) {
  UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
  surface(b, 18, 0x272a40);
  [b setTitleColor:color(0xf6f6ff, 1) forState:0];
  buttonTitle(b, title);
  b.titleLabel.font = [UIFont systemFontOfSize:15 weight:.27];
  b.titleLabel.adjustsFontSizeToFitWidth = 1;
  if (sel)
    [b addTarget:target
                  action:sel
        forControlEvents:UIControlEventTouchUpInside];
  [p addSubview:b];
  return b;
}
static void mainThread(Block b) {
  [[NSOperationQueue mainQueue] addOperationWithBlock:b];
}
@class TouchPad;
@interface Controller
    : UIViewController <AVCaptureMetadataOutputObjectsDelegate> {
  UILabel *brand, *state, *headline, *hint, *value;
  UIButton *pair, *vibration, *left, *right, *paste;
  UISlider *gain;
  UIView *rings[3];
  UILabel *zones[2];
  int startZone;
#if TARGET_OS_SIMULATOR
  NSMutableArray<NSString *> *recording;
#endif
  TouchPad *pad;
  UIView *dot1, *dot2, *camera;
  AVCaptureSession *capture;
  AVCaptureVideoPreviewLayer *preview;
  NSURLSessionWebSocketTask *socket;
  CADisplayLink *clock;
  NSTimer *longPress;
  UIImpactFeedbackGenerator *light, *firm;
  BOOL ready, buzz, held, drag, moved, ending, isLandscapeLayout;
  int count;
  Pt last;
  double began, at, fx, fy, wx, wy, vx, vy, glide;
}
- (void)handle:(UIEvent *)event phase:(int)phase;
- (void)clear;
- (void)disconnect;
- (void)stopCamera;
- (void)connect:(NSString *)s;
@end
@interface TouchPad : UIView
@property(nonatomic, weak) Controller *owner;
@end
@implementation TouchPad
- (void)touchesBegan:(NSSet *)s withEvent:(UIEvent *)e {
  [self.owner handle:e phase:0];
}
- (void)touchesMoved:(NSSet *)s withEvent:(UIEvent *)e {
  [self.owner handle:e phase:1];
}
- (void)touchesEnded:(NSSet *)s withEvent:(UIEvent *)e {
  [self.owner handle:e phase:2];
}
- (void)touchesCancelled:(NSSet *)s withEvent:(UIEvent *)e {
  [self.owner clear];
}
@end
@implementation Controller
- (void)viewDidLoad {
  [super viewDidLoad];
  UIView *v = self.view;
  v.backgroundColor = color(0x10121f, 1);
  brand = label(v, 27, .45, 0xffffff);
  brand.text = @"Magic Touch";
  state = label(v, 13, .1, 0xb9c2ee);
  pad = [TouchPad new];
  pad.owner = self;
  pad.multipleTouchEnabled = 1;
  pad.clipsToBounds = 1;
  surface(pad, 30, 0x232640);
  [v addSubview:pad];
  for (int i = 0; i < 2; i++) {
    UILabel *z = zones[i] = label(pad, 13, .3, 0xcdd3f6);
    z.text = i ? @"Правый клик" : @"Левый клик";
    z.textAlignment = NSTextAlignmentCenter;
    z.backgroundColor = color(0xb4baff, .095);
    z.userInteractionEnabled = NO;
    z.hidden = YES;
  }
  for (int i = 0; i < 3; i++) {
    UIView *ring = [UIView new];
    ring.userInteractionEnabled = 0;
    ring.layer.cornerRadius = 15 + 11 * i;
    ring.layer.borderWidth = 1.6;
    ring.layer.borderColor = color(0xb4baff, .8 - .24 * i).CGColor;
    [pad addSubview:ring];
    rings[i] = ring;
  }
  headline = label(pad, 22, .35, 0xffffff);
  hint = label(pad, 14, 0, 0xbac5e3);
  hint.numberOfLines = 4;
  hint.textAlignment = headline.textAlignment = 1;
  dot1 = [UIView new];
  dot2 = [UIView new];
  [pad addSubview:dot1];
  [pad addSubview:dot2];
  for (int i = 0; i < 2; i++) {
    UIView *d = i ? dot2 : dot1;
    surface(d, 27, 0xb7ccff);
    d.backgroundColor = color(0xcddaff, .3);
    d.hidden = 1;
    d.userInteractionEnabled = 0;
  }
  camera = [UIView new];
  camera.hidden = 1;
  camera.userInteractionEnabled = 0;
  [pad addSubview:camera];
  left = button(v, @"Левая", self, 0);
  [left addTarget:self
                action:@selector(press)
      forControlEvents:UIControlEventTouchDown];
  [left addTarget:self
                action:@selector(lift)
      forControlEvents:UIControlEventTouchUpInside |
                       UIControlEventTouchUpOutside |
                       UIControlEventTouchCancel];
  right = button(v, @"Правая", self, @selector(secondary));
  pair = button(v, @"Сканировать QR", self, @selector(scan));
  surface(pair, 18, 0x6251db);
  paste = button(v, @"Вставить ссылку", self, @selector(pasteURL));
  vibration = button(v, @"", self, @selector(toggle));
  buzz = ![defaults boolForKey:@"muted"];
  [self updateBuzz];
  gain = [UISlider new];
  gain.minimumValue = .4;
  gain.maximumValue = 3;
  float speed = [defaults floatForKey:@"speed"];
  gain.value = speed > 0 ? speed : 1.3;
  gain.tintColor = color(0xb0a5ff, 1);
  [gain addTarget:self
                action:@selector(speed)
      forControlEvents:UIControlEventValueChanged];
  [v addSubview:gain];
  value = label(v, 13, .23, 0xdedaff);
  [self speed];
  light = [[UIImpactFeedbackGenerator alloc] initWithStyle:0];
  firm = [[UIImpactFeedbackGenerator alloc] initWithStyle:1];
  clock = [CADisplayLink displayLinkWithTarget:self selector:@selector(frame:)];
  clock.preferredFramesPerSecond = [UIScreen mainScreen].maximumFramesPerSecond;
  clock.paused = 1;
  [clock addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
  [self disconnect];
}
- (void)viewDidLayoutSubviews {
  [super viewDidLayoutSubviews];
  Insets a = self.view.safeAreaInsets;
  Sz sz = self.view.bounds.size;
  double x = a.left + 15, y = a.top + 10, w = sz.width - x - a.right - 15,
         h = sz.height - y - a.bottom - 12;
  BOOL landscape = w > h;
  if (isLandscapeLayout != landscape) {
    [self clear];
    isLandscapeLayout = landscape;
  }
  double panel = isLandscapeLayout ? MIN(216., w * .36) : w, px = x + w - panel;
  brand.frame = box(px, y, panel, 34);
  state.frame = box(px, y + 34, panel, 21);
  double bottom = y + h,
         step = isLandscapeLayout ? MIN(60., (h - 57) / 4.) : 54;
  double row = bottom - step;
  gain.frame = box(px, row + 2, panel - 55, step - 4);
  value.frame = box(px + panel - 46, row, 46, step);
  row -= step;
  vibration.frame = box(px, row, panel, step - 7);
  row -= step;
  pair.frame = box(px, row, panel, step - 7);
  row -= step;
  left.frame = box(px, row, panel / 2 - 4, step - 7);
  right.frame = box(px + panel / 2 + 4, row, panel / 2 - 4, step - 7);
  paste.frame = box(px, row, panel, step - 7);
  pad.frame = isLandscapeLayout ? box(x, y, w - panel - 14, h)
                                : box(x, y + 66, w, row - y - 78);
  double pw = pad.bounds.size.width, ph = pad.bounds.size.height,
         zoneHeight = MIN(80., MAX(48., ph * .18));
  double split = floor(pw * .5);
  for (int i = 0; i < 2; i++) {
    zones[i].frame = box(i ? split + .5 : 0, ph - zoneHeight,
                         i ? pw - split - .5 : split - .5, zoneHeight);
    zones[i].hidden = !ready;
  }
  if (ready)
    ph -= zoneHeight;
  hint.hidden = ready && ph < 125;
  double cy = MAX(40., ph * .5 - 54);
  for (int i = 0; i < 3; i++) {
    double r = 15 + 11 * i;
    rings[i].frame = box(pw / 2 - r, cy - r, r * 2, r * 2);
    rings[i].hidden = ph < 210;
  }
  double base = hint.hidden ? (ph - 34) / 2
                : ph < 210  ? (ph - 108) / 2
                            : cy + 44;
  headline.frame = box(14, base, pw - 28, 34);
  hint.frame = box(16, base + 34, pw - 32, 76);
  camera.frame = pad.bounds;
  preview.frame = camera.bounds;
  if (preview) {
    long orientation = self.view.window.windowScene.interfaceOrientation;
    preview.connection.videoOrientation =
        (orientation == 3 || orientation == 4) ? orientation : 1;
  }
}
- (UIStatusBarStyle)preferredStatusBarStyle {
  return UIStatusBarStyleLightContent;
}
- (UIInterfaceOrientationMask)supportedInterfaceOrientations {
  return UIInterfaceOrientationMaskAllButUpsideDown;
}
- (BOOL)prefersHomeIndicatorAutoHidden {
  return ready;
}
- (void)speed {
  value.text = fmt(@"%.1f×", gain.value);
  [defaults setFloat:gain.value forKey:@"speed"];
}
- (void)updateBuzz {
  buttonTitle(vibration, buzz ? @"Вибрация · вкл" : @"Вибрация · выкл");
}
- (void)toggle {
  buzz = !buzz;
  [defaults setBool:!buzz forKey:@"muted"];
  [self updateBuzz];
  [self pulse:1];
}
- (void)pulse:(int)kind {
  if (!buzz)
    return;
  UIImpactFeedbackGenerator *g = kind ? firm : light;
  [g impactOccurredWithIntensity:kind ? .91 : .65];
  [g prepare];
}
- (void)notify:(long)kind {
  if (buzz)
    [[UINotificationFeedbackGenerator new] notificationOccurred:kind];
}
- (void)stopCamera {
  AVCaptureSession *s = capture;
  capture = nil;
  [preview removeFromSuperlayer];
  preview = nil;
  camera.hidden = 1;
  if (s)
    dispatch_async(dispatch_get_global_queue(0, 0), ^{
      [s stopRunning];
    });
  buttonTitle(pair, @"Сканировать QR");
}
- (void)startCamera {
  if (socket || capture)
    return;
  AVCaptureDevice *d =
      [AVCaptureDevice defaultDeviceWithMediaType:AVMediaTypeVideo];
  AVCaptureDeviceInput *input =
      d ? [AVCaptureDeviceInput deviceInputWithDevice:d error:0] : nil;
  AVCaptureSession *s = [AVCaptureSession new];
  AVCaptureMetadataOutput *out = [AVCaptureMetadataOutput new];
  if (!input || ![s canAddInput:input]) {
    state.text = @"Камера недоступна";
    return;
  }
  [s addInput:input];
  if (![s canAddOutput:out]) {
    state.text = @"Нет доступа к сканеру";
    return;
  }
  [s addOutput:out];
  [out setMetadataObjectsDelegate:self queue:dispatch_get_main_queue()];
  out.metadataObjectTypes = @[ AVMetadataObjectTypeQRCode ];
  capture = s;
  preview = [AVCaptureVideoPreviewLayer layerWithSession:s];
  preview.videoGravity = AVLayerVideoGravityResizeAspectFill;
  [camera.layer addSublayer:preview];
  camera.hidden = 0;
  [self.view setNeedsLayout];
  state.text = @"Наведи камеру на код с ПК";
  buttonTitle(pair, @"Отмена");
  dispatch_async(dispatch_get_global_queue(0, 0), ^{
    [s startRunning];
  });
}
- (void)captureOutput:(AVCaptureOutput *)o
    didOutputMetadataObjects:(NSArray<__kindof AVMetadataObject *> *)items
              fromConnection:(AVCaptureConnection *)c {
  if (!capture || ![items count])
    return;
  AVMetadataMachineReadableCodeObject *code = items[0];
  [self connect:code.stringValue];
}
- (void)scan {
  if (socket || capture) {
    [self disconnect];
    return;
  }
  [AVCaptureDevice requestAccessForMediaType:AVMediaTypeVideo
                           completionHandler:^(BOOL ok) {
                             mainThread(^{
                               if (ok)
                                 [self startCamera];
                               else
                                 self->state.text =
                                     @"Разреши камеру или вставь ссылку";
                             });
                           }];
}
- (void)pasteURL {
  [self connect:[UIPasteboard generalPasteboard].string];
}

- (void)disconnect {
  [self stopCamera];
  [self clear];
  ready = 0;
  [self.view setNeedsLayout];
  [socket cancel];
  socket = nil;
  [UIApplication sharedApplication].idleTimerDisabled = 0;
  state.text = @"Нет подключения";
  headline.text = @"Подключить ПК";
  hint.text = @"Открой Magic Touch на компьютере и отсканируй QR-код в одной "
              @"домашней сети Wi-Fi.";
  left.hidden = right.hidden = 1;
  paste.hidden = 0;
  buttonTitle(pair, @"Сканировать QR");
}
- (void)failed:(NSURLSessionWebSocketTask *)task {
  if (task != socket)
    return;
  [self disconnect];
  state.text = @"Связь прервана";
  hint.text = @"Проверь доступ к локальной сети и заново отсканируй код с ПК.";
  [self notify:2];
}
- (void)write:(NSString *)msg {
  NSURLSessionWebSocketTask *t = socket;
  if (!t)
    return;
  [t sendMessage:[[NSURLSessionWebSocketMessage alloc] initWithString:msg]
      completionHandler:^(NSError *err) {
        if (err)
          mainThread(^{
            [self failed:t];
          });
      }];
}
- (void)listen {
  NSURLSessionWebSocketTask *t = socket;
  [t receiveMessageWithCompletionHandler:^(NSURLSessionWebSocketMessage *m,
                                           NSError *err) {
    mainThread(^{
      if (t != self->socket)
        return;
      if (err || !m.string) {
        [self failed:t];
        return;
      }
      NSString *msg = m.string;
      if ([msg hasPrefix:@"pin:"] && msg.length == 8) {
        self->state.text = @"Проверка кода";
        self->headline.text = [msg substringFromIndex:4];
        self->hint.text = @"Сверь код на компьютере и нажми «Разрешить».";
        [self pulse:0];
      } else if ([msg isEqualToString:@"ready"]) {
        self->ready = 1;
        [self.view setNeedsLayout];
        self->state.text = @"●  Подключено по Wi-Fi";
        self->headline.text = @"Трекпад";
        self->hint.text = @"Один палец — курсор. Два — прокрутка или правый "
                          @"клик. Удерживай для перетаскивания.";
        self->left.hidden = self->right.hidden = 0;
        self->paste.hidden = 1;
        buttonTitle(self->pair, @"Отключиться");
        [self notify:0];
        [UIApplication sharedApplication].idleTimerDisabled = 1;
      }
      [self listen];
    });
  }];
}
- (void)connect:(NSString *)text {
  if (socket)
    return;
  int a, b, c, d, p;
  char path[17] = {0}, key[33] = {0}, extra;
  if (!text || text.length > 120 ||
      sscanf(text.UTF8String,
             "http://%3d.%3d.%3d.%3d:%5d/%16[A-Za-z0-9_-]/#%32[A-Za-z0-9_-]%c",
             &a, &b, &c, &d, &p, path, key, &extra) != 7 ||
      !path[15] || !key[31] || p < 1 || p > 65535 || b < 0 || c < 0 || d < 0 ||
      b > 255 || c > 255 || d > 255 ||
      !(a == 10 || (a == 172 && b >= 16 && b <= 31) ||
        (a == 192 && b == 168))) {
    state.text = @"Нужен QR-код Magic Touch";
    return;
  }
  [self stopCamera];
  NSString *host = fmt(@"%d.%d.%d.%d:%d", a, b, c, d, p);
  NSMutableURLRequest *r = [NSMutableURLRequest
      requestWithURL:[NSURL
                         URLWithString:fmt(@"ws://%@/%s/mouse", host, path)]];
  [r setValue:fmt(@"http://%@", host) forHTTPHeaderField:@"Origin"];
  socket = [[NSURLSession sharedSession] webSocketTaskWithRequest:r];
  [socket resume];
  [self write:fmt(@"%s", key)];
  [self listen];
  state.text = @"Подключение…";
  headline.text = @"Сопряжение";
  hint.text = @"Разреши доступ к локальной сети на iPhone.";
  paste.hidden = 1;
  buttonTitle(pair, @"Отмена");
}
- (void)send:(NSString *)cmd {
#if TARGET_OS_SIMULATOR
  if (recording) {
    [recording addObject:cmd];
    return;
  }
#endif
  if (ready)
    [self write:fmt(@"[\"%@\"]", cmd)];
}
- (void)press {
  if (!ready || drag || held)
    return;
  [longPress invalidate];
  glide = 0;
  [self flush];
  held = 1;
  [self send:@"down"];
  [self pulse:1];
  surface(left, 18, 0x6251db);
}
- (void)lift {
  if (!held && !drag)
    return;
  [self flush];
  held = drag = 0;
  moved = 1;
  [self send:@"up"];
  [self pulse:0];
  surface(left, 18, 0x272a40);
}
- (void)secondary {
  if (ready && !held && !drag) {
    glide = 0;
    [self send:@"right"];
    [self pulse:1];
  }
}
- (int)zoneAt:(CGPoint)p {
  if (!ready || p.y < CGRectGetMinY(zones[0].frame) ||
      !CGRectContainsPoint(pad.bounds, p))
    return 0;
  return p.x < floor(pad.bounds.size.width * .5) ? 1 : 2;
}
- (void)highlightZone:(int)zone {
  for (int i = 0; i < 2; i++) {
    BOOL active = zone == i + 1;
    zones[i].backgroundColor =
        active ? color(0x9a91ff, .48) : color(0xb4baff, .095);
    zones[i].textColor = color(active ? 0xffffff : 0xcdd3f6, 1);
  }
}
- (void)clear {
  startZone = 0;
  [self highlightZone:0];
  [longPress invalidate];
  longPress = nil;
  glide = fx = fy = vx = vy = wx = wy = 0;
  clock.paused = 1;
  [self lift];
  count = 0;
  dot1.hidden = dot2.hidden = 1;
  ending = 0;
}
- (void)flush {
  int x = (int)fx, y = (int)fy;
  fx -= x;
  fy -= y;
  if (ready && (x || y))
    [self write:fmt(@"[\"move\",%d,%d]", MAX(-360, MIN(x, 360)),
                    MAX(-360, MIN(y, 360)))];
  x = (int)wx;
  y = (int)wy;
  wx -= x;
  wy -= y;
  if (ready && (x || y))
    [self write:fmt(@"[\"wheel\",%d,%d]", MAX(-600, MIN(x, 600)),
                    MAX(-600, MIN(y, 600)))];
}
- (void)frame:(id)link {
  if (glide) {
    double now = CACurrentMediaTime(), dt = MIN(.032, now - glide) * 1000;
    glide = now;
    double f = exp(-dt / 165);
    vx *= f;
    vy *= f;
    wx += vx * dt;
    wy += vy * dt;
    if (hypot(vx, vy) < .055)
      glide = 0;
  }
  [self flush];
  clock.paused = !glide;
}
- (void)handle:(UIEvent *)e phase:(int)phase {
  if (!ready)
    return;
  NSArray *points = [[e touchesForView:pad] allObjects];
  int n = 0;
  Pt pos = {0, 0};
  double now = CACurrentMediaTime();
  for (U i = 0; i < points.count; i++) {
    UITouch *t = points[i];
    if (t.phase == UITouchPhaseEnded || t.phase == UITouchPhaseCancelled)
      continue;
    if (n >= 2) {
      [self clear];
      return;
    }
    Pt p = [t locationInView:pad];
    pos.x += p.x;
    pos.y += p.y;
    UIView *dot = n ? dot2 : dot1;
    dot.frame = box(p.x - 27, p.y - 27, 54, 54);
    n++;
  }
  dot1.hidden = n < 1;
  dot2.hidden = n < 2;
  [self contacts:n center:pos phase:phase time:now];
}
- (void)contacts:(int)n center:(Pt)pos phase:(int)phase time:(double)now {
  if (phase == 2) {
    [self highlightZone:0];
    [longPress invalidate];
    if (!count)
      return;
    if (n) {
      ending = 1;
      return;
    }
    [self flush];
    if (drag)
      [self lift];
    else if (!held && !moved && now - began < .3) {
      if (count == 2 || startZone == 2)
        [self secondary];
      else {
        [self send:@"click"];
        [self pulse:0];
      }
    } else if (count == 2 && moved && now - at < .075 && hypot(vx, vy) > .32) {
      glide = now;
      clock.paused = 0;
    }
    count = 0;
    ending = 0;
    return;
  }
  if (!n)
    return;
  pos.x /= n;
  pos.y /= n;
  if (phase == 0) {
    [longPress invalidate];
    if (drag)
      [self lift];
    glide = vx = vy = wx = wy = 0;
    count = n;
    startZone = n == 1 && !held ? [self zoneAt:pos] : 0;
    [self highlightZone:startZone];
    last = pos;
    at = began = now;
    moved = ending = 0;
    if (buzz) {
      [light prepare];
      [firm prepare];
    }
    if (n == 1 && !held && startZone != 2)
      longPress = [NSTimer
          scheduledTimerWithTimeInterval:.41
                                 repeats:0
                                   block:^(NSTimer *t) {
                                     if (self->count == 1 && !self->moved &&
                                         self->ready && !self->held) {
                                       [self press];
                                       self->held = 0;
                                       self->drag = 1;
                                     }
                                   }];
    return;
  }
  if (ending || count != n)
    return;
  double x = pos.x - last.x, y = pos.y - last.y, d = hypot(x, y),
         dt = MAX(4., (now - at) * 1000);
  if (!moved && d < (drag || held ? 1 : startZone ? 6 : 3))
    return;
  if (!moved)
    [self highlightZone:0];
  moved = 1;
  [longPress invalidate];
  last = pos;
  at = now;
  if (n == 1) {
    double speed = d / dt,
           k = gain.value * (.82 + 2.55 * speed / (speed + .78));
    fx += x * k;
    fy += y * k;
  } else {
    double ax = __builtin_fabs(x) > __builtin_fabs(y) * 1.3 ? -x * 2.4 : 0,
           ay = ax ? 0 : y * 2.4;
    wx += ax;
    wy += ay;
    vx = (vx + ax / dt) * .5;
    vy = (vy + ay / dt) * .5;
  }
  clock.paused = 0;
}
#if TARGET_OS_SIMULATOR
- (BOOL)testClickZones {
  if (ready || socket)
    return NO;
  ready = YES;
  recording = [NSMutableArray array];
  [self.view setNeedsLayout];
  [self.view layoutIfNeeded];
  CGRect bounds = pad.bounds;
  CGPoint l = CGPointMake(bounds.size.width * .25, bounds.size.height - 24);
  CGPoint r = CGPointMake(bounds.size.width * .75, bounds.size.height - 24);
  CGPoint top = CGPointMake(bounds.size.width * .75, 10);
  BOOL ok =
      [self zoneAt:l] == 1 && [self zoneAt:r] == 2 && [self zoneAt:top] == 0;
  BOOL oldBuzz = buzz;
  buzz = NO;
  for (int i = 0; i < 4; i++) {
    [self contacts:1 center:i == 0 ? l : i == 1 ? r : top phase:0 time:1];
    if (i == 3)
      [self contacts:1 center:r phase:1 time:1.1];
    [self contacts:0 center:CGPointZero phase:2 time:1.16];
  }
  [self contacts:2 center:CGPointMake(l.x + r.x, l.y + r.y) phase:0 time:2];
  [self contacts:0 center:CGPointZero phase:2 time:2.12];
  ok = ok &&
       [recording isEqualToArray:@[ @"click", @"right", @"click", @"right" ]];
  [self clear];
  ready = NO;
  buzz = oldBuzz;
  recording = nil;
  [self.view setNeedsLayout];
  return ok;
}
#endif
@end
@interface MTScene : UIResponder <UIWindowSceneDelegate>
@property(strong, nonatomic) UIWindow *window;
@property(strong, nonatomic) Controller *root;
@end
@implementation MTScene
- (void)scene:(UIScene *)scene
    willConnectToSession:(UISceneSession *)session
                 options:(UISceneConnectionOptions *)options {
  self.window = [[UIWindow alloc] initWithWindowScene:(UIWindowScene *)scene];
  self.root = [Controller new];
  self.window.rootViewController = self.root;
  [self.window makeKeyAndVisible];
#if TARGET_OS_SIMULATOR
  dispatch_after(
      dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), dispatch_get_main_queue(),
      ^{
        if (self.root.view.window && self.root.view.bounds.size.width > 0 &&
            [self.root testClickZones]) {
          [@"ready"
              writeToFile:[NSHomeDirectory() stringByAppendingPathComponent:
                                                 @"Documents/ui-ready"]
               atomically:YES
                 encoding:NSUTF8StringEncoding
                    error:nil];
        }
      });
#endif
}
- (void)sceneWillResignActive:(UIScene *)scene {
  [self.root clear];
}
- (void)sceneDidEnterBackground:(UIScene *)scene {
  [self.root disconnect];
}
@end
@interface MTApp : UIResponder <UIApplicationDelegate>
@end
@implementation MTApp
@end
int main(int argc, char **argv) {
  @autoreleasepool {
    return UIApplicationMain(argc, argv, nil, NSStringFromClass([MTApp class]));
  }
}
