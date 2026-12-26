#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <CoreFoundation/CoreFoundation.h>
#import <dlfcn.h>
#import <math.h>

typedef void (*MRInfoFn)(dispatch_queue_t, void (^)(CFDictionaryRef));
typedef void (*MRSourceFn)(dispatch_queue_t, void (^)(CFStringRef));
typedef Boolean (*MRCommandFn)(NSInteger, id);
static MRInfoFn readInfo;
static MRSourceFn readSource;
static MRCommandFn sendCommand;
static UIColor *color(unsigned hex) {return [UIColor colorWithRed:((hex>>16)&255)/255.0 green:((hex>>8)&255)/255.0 blue:(hex&255)/255.0 alpha:1];}
static UILabel *label(NSString *s, UIFont *font, UIColor *c) {
    UILabel *l=[UILabel new]; l.text=s; l.font=font; l.textColor=c; l.textAlignment=NSTextAlignmentCenter; l.numberOfLines=2; return l;
}

@interface Turntable : UIView
@property(nonatomic,strong) UIView *disc;
@property(nonatomic,strong) UIImageView *cover;
@property(nonatomic,strong) UILabel *monogram;
@property(nonatomic,strong) CAShapeLayer *grooves;
@property(nonatomic,strong) CAShapeLayer *arm;
@property(nonatomic,strong) CAShapeLayer *armShadow;
@property(nonatomic,strong) CAShapeLayer *pivot;
@property BOOL playing;
@property BOOL hasTrack;
@property CGFloat rotation;
@property(nonatomic,strong) CADisplayLink *link;
@property CFTimeInterval last;
- (void)setArtwork:(UIImage*)img;
@end

@implementation Turntable
- (instancetype)init {
    if ((self=[super initWithFrame:CGRectZero])) {
        self.backgroundColor=color(0x514C40); self.layer.cornerRadius=30; self.layer.masksToBounds=YES;
        self.disc=[UIView new]; self.disc.backgroundColor=color(0x171513); self.disc.layer.masksToBounds=YES;
        [self addSubview:self.disc];
        self.grooves=[CAShapeLayer layer]; self.grooves.strokeColor=color(0x393530).CGColor; self.grooves.fillColor=nil; self.grooves.lineWidth=0.7; [self.disc.layer addSublayer:self.grooves];
        self.cover=[UIImageView new]; self.cover.contentMode=UIViewContentModeScaleAspectFill; self.cover.clipsToBounds=YES; self.cover.backgroundColor=color(0xA58469); [self.disc addSubview:self.cover];
        self.monogram=label(@"ER",[UIFont fontWithName:@"Georgia" size:32] ?: [UIFont systemFontOfSize:32],color(0x33241F)); [self.cover addSubview:self.monogram];
        self.armShadow=[CAShapeLayer layer]; self.armShadow.strokeColor=[UIColor colorWithWhite:0 alpha:0.5].CGColor; self.armShadow.lineWidth=10; self.armShadow.lineCap=kCALineCapRound; self.armShadow.fillColor=nil; [self.layer addSublayer:self.armShadow];
        self.arm=[CAShapeLayer layer]; self.arm.strokeColor=color(0xD6C6AF).CGColor; self.arm.lineWidth=6; self.arm.lineCap=kCALineCapRound; self.arm.lineJoin=kCALineJoinRound; self.arm.fillColor=nil; [self.layer addSublayer:self.arm];
        self.pivot=[CAShapeLayer layer]; self.pivot.fillColor=color(0x33241F).CGColor; self.pivot.strokeColor=color(0xC4B7A9).CGColor; self.pivot.lineWidth=2; [self.layer addSublayer:self.pivot];
    } return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w=self.bounds.size.width,h=self.bounds.size.height;
    CGFloat d=MIN(h*.83,w*.77);
    self.disc.bounds=CGRectMake(0,0,d,d); self.disc.center=CGPointMake(w*.43,h*.53); self.disc.layer.cornerRadius=d/2;
    self.grooves.frame=self.disc.bounds;
    UIBezierPath *p=[UIBezierPath bezierPath];
    for(CGFloat r=d*.22;r<d*.49;r+=d*.013){[p moveToPoint:CGPointMake(d/2+r,d/2)];[p addArcWithCenter:CGPointMake(d/2,d/2) radius:r startAngle:0 endAngle:M_PI*2 clockwise:YES];}
    self.grooves.path=p.CGPath;
    CGFloat art=d*.41;self.cover.frame=CGRectMake((d-art)/2,(d-art)/2,art,art); self.cover.layer.cornerRadius=art/2;self.monogram.frame=self.cover.bounds;
    self.pivot.frame=self.bounds; CGFloat x=w*.86,y=h*.14;
    self.pivot.path=[UIBezierPath bezierPathWithOvalInRect:CGRectMake(x-12,y-12,24,24)].CGPath;
    [self updateArm:NO];
}
- (void)updateArm:(BOOL)animated {
    CGFloat w=self.bounds.size.width,h=self.bounds.size.height; if(w<1||h<1)return;
    CGFloat x=w*.86,y=h*.14; CGPoint tip=self.hasTrack?CGPointMake(w*.69,h*.51):CGPointMake(w*.90,h*.76);
    UIBezierPath *p=[UIBezierPath bezierPath];[p moveToPoint:CGPointMake(x,y)];[p addLineToPoint:CGPointMake(w*.84,h*.36)];[p addLineToPoint:tip];[p addLineToPoint:CGPointMake(tip.x-4,tip.y+12)];
    if(animated && self.arm.path){CABasicAnimation *a=[CABasicAnimation animationWithKeyPath:@"path"];a.fromValue=(__bridge id)(self.arm.presentationLayer ? ((CAShapeLayer*)self.arm.presentationLayer).path:self.arm.path);a.toValue=(__bridge id)p.CGPath;a.duration=.45;[self.arm addAnimation:a forKey:@"swing"];}
    self.arm.frame=self.bounds;self.armShadow.frame=self.bounds;self.arm.path=p.CGPath;self.armShadow.path=p.CGPath;
}
- (void)setHasTrack:(BOOL)hasTrack {if(_hasTrack==hasTrack)return; _hasTrack=hasTrack;[self updateArm:YES];}
- (void)setPlaying:(BOOL)playing {
    if(_playing==playing)return;_playing=playing;self.last=0;
    if(playing){self.link=[CADisplayLink displayLinkWithTarget:self selector:@selector(tick:)];[self.link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];}
    else {[self.link invalidate];self.link=nil;}
}
- (void)tick:(CADisplayLink*)l {if(self.last>0){self.rotation=fmod(self.rotation+(l.timestamp-self.last)*2*M_PI/3.6,2*M_PI);self.disc.transform=CGAffineTransformMakeRotation(self.rotation);} self.last=l.timestamp;}
- (void)setArtwork:(UIImage*)img {self.cover.image=img;self.monogram.hidden=img!=nil;}
@end

@interface PlayerVC:UIViewController
@property(nonatomic,strong) Turntable *table;
@property(nonatomic,strong) UILabel *titleLabel;
@property(nonatomic,strong) UILabel *artistLabel;
@property(nonatomic,strong) UILabel *statusLabel;
@property(nonatomic,strong) UIButton *previous;
@property(nonatomic,strong) UIButton *play;
@property(nonatomic,strong) UIButton *next;
@property(nonatomic,strong) NSTimer *poll;
@property NSUInteger generation;
@property BOOL confirmedSpotify;
@property BOOL hasTrack;
@property BOOL demo;
@property BOOL lastPlaying;
@property(nonatomic,strong) NSString *trackKey;
@end

@implementation PlayerVC
- (UIButton*)button:(NSString*)symbol action:(SEL)sel {
    UIButton *b=[UIButton buttonWithType:UIButtonTypeSystem];[b setImage:[UIImage systemImageNamed:symbol] forState:UIControlStateNormal];b.tintColor=color(0xEDE4D8);b.backgroundColor=color(0x33241F);b.layer.cornerRadius=24;b.translatesAutoresizingMaskIntoConstraints=NO;[b.widthAnchor constraintEqualToConstant:55].active=YES;[b.heightAnchor constraintEqualToConstant:52].active=YES;[b addTarget:self action:sel forControlEvents:UIControlEventTouchUpInside];return b;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor=color(0x211D19);
    UILabel *brand=label(@"ENCRE ROYALE",[UIFont fontWithName:@"Georgia" size:25] ?: [UIFont systemFontOfSize:25],color(0xEDE4D8));
    UILabel *subtitle=label(@"VINYL",[UIFont systemFontOfSize:13 weight:UIFontWeightSemibold],color(0xC4B7A9));
    self.table=[Turntable new];
    self.titleLabel=label(@"Nothing playing",[UIFont systemFontOfSize:25 weight:UIFontWeightSemibold],color(0xEDE4D8));
    self.artistLabel=label(@"Start Spotify, then return here.",[UIFont systemFontOfSize:16],color(0xC4B7A9));
    self.statusLabel=label(@"Connecting to local Now Playing…",[UIFont systemFontOfSize:13],color(0xC4B7A9));self.statusLabel.numberOfLines=3;
    self.previous=[self button:@"backward.fill" action:@selector(back)]; self.play=[self button:@"play.fill" action:@selector(toggle)]; self.next=[self button:@"forward.fill" action:@selector(forward)];
    UIStackView *buttons=[[UIStackView alloc]initWithArrangedSubviews:@[self.previous,self.play,self.next]];buttons.axis=UILayoutConstraintAxisHorizontal;buttons.spacing=18;buttons.alignment=UIStackViewAlignmentCenter;
    UIButton *open=[UIButton buttonWithType:UIButtonTypeSystem];[open setTitle:@"Open Spotify" forState:UIControlStateNormal];open.tintColor=color(0xEDE4D8);[open addTarget:self action:@selector(openSpotify) forControlEvents:UIControlEventTouchUpInside];
    UIButton *demo=[UIButton buttonWithType:UIButtonTypeSystem];[demo setTitle:@"Toggle demo mode" forState:UIControlStateNormal];demo.tintColor=color(0xC4B7A9);[demo addTarget:self action:@selector(toggleDemo) forControlEvents:UIControlEventTouchUpInside];
    UIStackView *stack=[[UIStackView alloc]initWithArrangedSubviews:@[brand,subtitle,self.table,self.titleLabel,self.artistLabel,buttons,self.statusLabel,open,demo]];
    stack.axis=UILayoutConstraintAxisVertical;stack.alignment=UIStackViewAlignmentCenter;stack.spacing=11;stack.translatesAutoresizingMaskIntoConstraints=NO;
    [self.view addSubview:stack];
    UILayoutGuide *safe=self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[[stack.centerXAnchor constraintEqualToAnchor:safe.centerXAnchor],[stack.centerYAnchor constraintEqualToAnchor:safe.centerYAnchor],[stack.widthAnchor constraintLessThanOrEqualToAnchor:safe.widthAnchor multiplier:.9],[stack.topAnchor constraintGreaterThanOrEqualToAnchor:safe.topAnchor constant:10],[stack.bottomAnchor constraintLessThanOrEqualToAnchor:safe.bottomAnchor constant:-10],[self.table.widthAnchor constraintEqualToAnchor:stack.widthAnchor],[self.table.heightAnchor constraintEqualToAnchor:self.table.widthAnchor multiplier:.72]]];
    NSLayoutConstraint *preferred=[stack.widthAnchor constraintEqualToConstant:420];preferred.priority=750;preferred.active=YES;
    [self.table.heightAnchor constraintLessThanOrEqualToConstant:310].active=YES;
    [self setControls:NO];
    void *handle=dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote",RTLD_LAZY);
    if(handle){readInfo=(MRInfoFn)dlsym(handle,"MRMediaRemoteGetNowPlayingInfo");readSource=(MRSourceFn)dlsym(handle,"MRMediaRemoteGetNowPlayingApplicationDisplayID");sendCommand=(MRCommandFn)dlsym(handle,"MRMediaRemoteSendCommand");}
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(didActivate:) name:UIApplicationDidBecomeActiveNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(willDeactivate:) name:UIApplicationWillResignActiveNotification object:nil];
    [self startPolling];
}
- (void)setControls:(BOOL)enabled {self.previous.enabled=enabled;self.play.enabled=enabled;self.next.enabled=enabled;for(UIButton *b in @[self.previous,self.play,self.next])b.alpha=enabled?1:.4;}
- (void)didActivate:(NSNotification*)n {[self startPolling];}
- (void)willDeactivate:(NSNotification*)n {[self stopPolling];}
- (void)pollTick:(NSTimer*)timer {[self refresh];}
- (void)startPolling {if(self.poll)return;[self refresh];self.poll=[NSTimer scheduledTimerWithTimeInterval:2 target:self selector:@selector(pollTick:) userInfo:nil repeats:YES];if(self.demo&&self.lastPlaying)self.table.playing=YES;}
- (void)stopPolling {[self.poll invalidate];self.poll=nil;self.table.playing=NO;self.generation++;}
- (void)refresh {
    if(self.demo)return;
    if(!readInfo){self.statusLabel.text=@"MediaRemote is unavailable on this device.";[self setControls:NO];return;}
    NSUInteger g=++self.generation;
    __block NSDictionary *info=nil;__block NSString *source=nil;__block BOOL infoDone=NO,sourceDone=(readSource==NULL);
    __weak typeof(self) weakSelf=self;
    void (^finish)(void)=^{PlayerVC *s=weakSelf;if(!s||s.generation!=g||s.demo||!infoDone||!sourceDone)return;[s displayInfo:info source:source];};
    readInfo(dispatch_get_main_queue(),^(CFDictionaryRef d){info=d?[(__bridge NSDictionary*)d copy]:nil;infoDone=YES;finish();});
    if(readSource)readSource(dispatch_get_main_queue(),^(CFStringRef ident){source=ident?[(__bridge NSString*)ident copy]:nil;sourceDone=YES;finish();});
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(1.5*NSEC_PER_SEC)),dispatch_get_main_queue(),^{if(weakSelf.generation!=g)return; if(!infoDone){weakSelf.statusLabel.text=@"No reply from local Now Playing. Try demo mode.";} if(infoDone&&!sourceDone){sourceDone=YES;finish();}});
}
- (void)displayInfo:(NSDictionary*)info source:(NSString*)source {
    NSString *title=info[@"kMRMediaRemoteNowPlayingInfoTitle"];
    NSString *artist=info[@"kMRMediaRemoteNowPlayingInfoArtist"];
    NSNumber *rate=info[@"kMRMediaRemoteNowPlayingInfoPlaybackRate"];
    BOOL spotify=source.length&&[source.lowercaseString containsString:@"spotify"];
    self.confirmedSpotify=spotify;
    if(source.length&&!spotify){title=nil;artist=nil;}
    self.hasTrack=[title isKindOfClass:NSString.class]&&title.length>0;
    self.lastPlaying=self.hasTrack&&[rate respondsToSelector:@selector(doubleValue)]&&rate.doubleValue>0;
    self.table.hasTrack=self.hasTrack;self.table.playing=self.lastPlaying;
    self.titleLabel.text=self.hasTrack?title:@"Nothing playing";
    self.artistLabel.text=self.hasTrack&&[artist isKindOfClass:NSString.class]?artist:@"Start Spotify, then return here.";
    NSData *data=info[@"kMRMediaRemoteNowPlayingInfoArtworkData"];UIImage *image=self.hasTrack&&[data isKindOfClass:NSData.class]? [UIImage imageWithData:data]:nil;
    [self.table setArtwork:image];
    self.statusLabel.text=source.length&&!spotify?@"Another media app is active.":self.hasTrack?(spotify?(self.lastPlaying?@"Spotify • Playing":@"Spotify • Paused"):@"Media source not verified • controls disabled"):@"Waiting for local Spotify metadata.";
    [self.play setImage:[UIImage systemImageNamed:self.lastPlaying?@"pause.fill":@"play.fill"] forState:UIControlStateNormal];
    [self setControls:self.hasTrack&&spotify&&sendCommand!=NULL];
}
- (void)command:(NSInteger)c {if(self.demo){if(c==2){self.lastPlaying=!self.lastPlaying;self.table.playing=self.lastPlaying;[self.play setImage:[UIImage systemImageNamed:self.lastPlaying?@"pause.fill":@"play.fill"] forState:UIControlStateNormal];}return;}if(sendCommand&&self.confirmedSpotify&&self.hasTrack){Boolean ok=sendCommand(c,nil);if(!ok)self.statusLabel.text=@"Media command was declined.";dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(0.3*NSEC_PER_SEC)),dispatch_get_main_queue(),^{[self refresh];});}}
- (void)back{[self command:5];}
- (void)toggle{[self command:2];}
- (void)forward{[self command:4];}
- (void)openSpotify {
    [UIApplication.sharedApplication openURL:[NSURL URLWithString:@"spotify:"] options:@{} completionHandler:^(BOOL ok){if(!ok)self.statusLabel.text=@"Spotify did not open. Launch it from Home Screen.";}];
}
- (void)toggleDemo {
    self.generation++;self.demo=!self.demo;
    if(self.demo){self.titleLabel.text=@"Midnight in the Library";self.artistLabel.text=@"Visual demonstration — no audio";self.statusLabel.text=@"DEMO • Not connected to Spotify";self.table.hasTrack=YES;self.lastPlaying=YES;self.table.playing=YES;[self.table setArtwork:nil];[self.play setImage:[UIImage systemImageNamed:@"pause.fill"] forState:UIControlStateNormal];[self setControls:YES];self.previous.enabled=NO;self.next.enabled=NO;}
    else{self.table.playing=NO;self.table.hasTrack=NO;self.titleLabel.text=@"Connecting…";self.artistLabel.text=@"Local Now Playing";[self setControls:NO];[self refresh];}
}
@end

@interface AppDelegate:UIResponder<UIApplicationDelegate>
@property(nonatomic,strong) UIWindow *window;
@end
@implementation AppDelegate
- (BOOL)application:(UIApplication*)application didFinishLaunchingWithOptions:(NSDictionary*)options {
    self.window=[[UIWindow alloc]initWithFrame:UIScreen.mainScreen.bounds];self.window.rootViewController=[PlayerVC new];[self.window makeKeyAndVisible];return YES;
}
@end
int main(int argc,char**argv){@autoreleasepool{return UIApplicationMain(argc,argv,nil,NSStringFromClass(AppDelegate.class));}}
