import Foundation
import PokerCore
import Testing
import Training

@Suite struct SixMaxProfileTests {
    let passive = SixMaxProfile(width:180,aggression:0,bluff:0,name:"跟到底")
    let active = SixMaxProfile(width:180,aggression:100,bluff:100,name:"施压者")

    @Test func customAndPresetProfilesRoundTripAndConstrainInput() throws {
        let long = SixMaxProfile(width:800,aggression:-10,bluff:101,name:"  甲\n乙\u{2028}丙丁戊己庚  ")
        #expect(long.label == "甲乙丙丁戊己")
        #expect(long.width == 180 && long.aggression == 0 && long.bluff == 100)
        let profiles = SixMaxProfile.defaults + [long,passive,active]
        let restored = try JSONDecoder().decode([SixMaxProfile].self,from:JSONEncoder().encode(profiles))
        #expect(restored == profiles)
        #expect(restored.compactMap(\.preset) == SixMaxStyle.allCases)
        let outside = Data(#"{"width":1,"aggression":150,"bluff":-1,"name":" "}"#.utf8)
        let fixed = try JSONDecoder().decode(SixMaxProfile.self,from:outside)
        #expect(fixed == SixMaxProfile(width:50,aggression:100,bluff:0))
        #expect(fixed.label == "自定义")
    }

    @Test func parametersAffectRealActionsIndependently() throws {
        let turn = SixMaxTurn(seat:0,hole:try Cards.parse("Ks Jh"),board:[],
                              stacks:[10000,10000,10000,10000,9950,9900],contributions:[0,0,0,0,50,100],
                              folded:[],pot:150,cost:100,minRaiseTo:200,maxRaiseTo:10000,
                              available:[.fold,.call,.raise,.allIn],actions:[])
        let tight = SixMaxProfile(width:50,aggression:0,bluff:0)
        let raise = SixMaxProfile(width:180,aggression:100,bluff:0)
        #expect(SixMaxBot.choose(turn,profile:tight,seed:42).kind == .fold)
        #expect(SixMaxBot.choose(turn,profile:passive,seed:42).kind == .call)
        #expect(SixMaxBot.choose(turn,profile:raise,seed:42).kind == .raise)
        let river = SixMaxTurn(seat:3,hole:try Cards.parse("7s 2c"),board:try Cards.parse("Kd Jh 9s 5h 4d"),
                               stacks:[10000,10000,10000,9500,9950,9500],contributions:[0,0,0,0,0,0],
                               folded:[0,1,2,4],pot:1050,cost:0,minRaiseTo:100,maxRaiseTo:9500,
                               available:[.check,.bet,.allIn],actions:[HandAction("BB",.check,street:5)])
        #expect(SixMaxBot.choose(river,profile:raise,seed:24).kind == .check)
        #expect(SixMaxBot.choose(river,profile:active,seed:24).kind == .bet)
        for style in SixMaxStyle.allCases {
            #expect(SixMaxBot.choose(river,profile:SixMaxProfile(style),seed:55) == SixMaxBot.choose(river,style:style,seed:55))
        }
    }

    @Test func changesKeepDealNetAndPlayerIdentity() throws {
        var game = try SixMaxSession(seed:90)
        let original = game.hand.visibleHands, id = game.id, stacks = game.hand.stacks
        var profiles = SixMaxProfile.defaults
        profiles[0] = passive
        profiles[4] = active
        #expect(throws:LabError.self) { try game.setProfilesBeforeAction([]) }
        try game.setProfilesBeforeAction(profiles)
        #expect(game.id == id && game.hand.visibleHands == original && game.hand.stacks == stacks)
        for i in 0..<7 {
            #expect(game.profile(at:game.hand.hero) == nil)
            for player in 1...5 {
                #expect(game.profile(at:game.seat(for:player)) == profiles[player-1])
            }
            try game.act(.init(.fold))
            #expect(throws:LabError.self) { try game.setProfilesBeforeAction(SixMaxProfile.defaults) }
            for _ in 0..<4 { try game.act(.init(.fold)) }
            let net = game.net, record = try #require(game.record())
            #expect(record.sixMaxProfiles == profiles)
            #expect(throws:LabError.self) { try game.next(profiles:[passive]) }
            if i == 1 {
                profiles.swapAt(0,4)
                try game.next(seed:31,profiles:profiles)
            } else { try game.next(seed:32) }
            try game.setProfilesBeforeAction(profiles)
            #expect(game.net == net && game.profiles == profiles)
        }
    }

    @Test func liveSavedAndCachedAnalysisRespectEachHandsProfiles() throws {
        var profiles = SixMaxProfile.defaults
        profiles[0] = active
        var game = try SixMaxSession(seed:72,profiles:profiles)
        try game.act(.init(.call))
        try game.act(.init(.raise,to:300))
        for _ in 0..<4 { try game.act(.init(.fold)) }
        let turn = try #require(game.hand.turn)
        let pending = try SixMaxSpot.pending(turn,startingStacks:game.hand.startingStacks,profiles:profiles)
        try game.act(.init(.fold))
        let record = try #require(game.record())
        let saved = try JSONDecoder().decode(HandHistory.self,from:JSONEncoder().encode(record))
        let live = try #require(game.reviewInput().decisions.last)
        let replay = try #require(saved.reviewInput().decisions.last)
        #expect(replay.profile(at:1) == active && replay.profile(at:0) == SixMaxProfile(.steady))
        #expect(try SixMaxComment(instant:replay).reason.contains(active.label))
        let cache = SixMaxRangeCache()
        let warm = try pending.prepare(samples:48,cache:cache,warmPresets:true).outlook(for:.init(.fold))
        #expect(try replay.estimate(samples:48) == warm)
        #expect(try live.estimate(samples:48) == warm)
        var legacy = saved
        legacy.sixMaxProfiles = nil
        let prior = try #require(legacy.reviewInput().decisions.last)
        #expect(prior.profiles == SixMaxProfile.defaults)
        let original = try prior.estimate(samples:48)
        #expect(try prior.prepare(samples:48,cache:cache).outlook(for:.init(.fold)) == original)
        #expect(warm != original)
    }
}
