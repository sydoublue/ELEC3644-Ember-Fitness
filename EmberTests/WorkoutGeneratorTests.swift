import XCTest
@testable import Ember

/// The proposal requires selection to stay "a testable rule engine" where
/// "the same inputs always produce the same workout plan". These tests pin that down.
final class WorkoutGeneratorTests: XCTestCase {

    let generator = WorkoutGenerator()

    // Step 1 — intensity
    func testTimingByDifficulty() {
        XCTAssertEqual(WorkoutGenerator.timing(forDifficulty: 1).work, 30)
        XCTAssertEqual(WorkoutGenerator.timing(forDifficulty: 2).rest, 30)
        XCTAssertEqual(WorkoutGenerator.timing(forDifficulty: 3).work, 40)
        XCTAssertEqual(WorkoutGenerator.timing(forDifficulty: 3).rest, 20)
        XCTAssertEqual(WorkoutGenerator.timing(forDifficulty: 5).work, 50)
        XCTAssertEqual(WorkoutGenerator.timing(forDifficulty: 5).rest, 10)
    }

    // Step 2 — length
    func testSlotsFitDuration() {
        let plan = generator.generate(SetupInput(feeling: .okay, duration: 10))
        XCTAssertEqual(plan.items.count, 10)
        XCTAssertTrue(plan.items.allSatisfy { $0.totalSeconds == 60 })
    }

    func testDiscomfortReservesLastMinuteForRecovery() {
        let plan = generator.generate(SetupInput(feeling: .okay, duration: 10, discomfort: [.knees]))
        XCTAssertEqual(plan.mainItems.count, 9)
        XCTAssertEqual(plan.items.last?.exerciseID, "knee-ease")
        XCTAssertEqual(plan.items.last?.isRecovery, true)
    }

    // Step 3 — rotation
    func testCategoryRotation() {
        let plan = generator.generate(SetupInput(feeling: .okay, duration: 10))
        let cats = plan.items.map { $0.exercise.category }
        XCTAssertEqual(Array(cats.prefix(5)), [.push, .squat, .hinge, .core, .mobility])
    }

    func testDisabledCategoryIsSkipped() {
        let plan = generator.generate(SetupInput(feeling: .okay, duration: 10, disabledCategories: [.push]))
        XCTAssertFalse(plan.items.contains { $0.exercise.category == .push })
    }

    // Step 4 — limitations
    func testQuietRoomHasNoJumping() {
        for loc in [Location.quietRoom] {
            let plan = generator.generate(SetupInput(feeling: .great, duration: 30, location: loc))
            XCTAssertFalse(plan.items.contains { $0.exercise.isJumping }, "\(loc) should not include jumping")
        }
    }

    func testGymAndHomeAllowJumping() {
        guard let jump = ExerciseLibrary.all.first(where: { $0.isJumping }) else {
            return XCTFail("library should include a jumping move")
        }
        for loc in [Location.home, .gym] {
            let input = SetupInput(feeling: .great, duration: 30, location: loc)
            XCTAssertNil(generator.exclusionReason(for: jump, input: input), "\(loc)")
            XCTAssertTrue(generator.eligible(in: jump.category, input: input).contains(where: \.isJumping))
        }
    }

    func testOutdoorsSkipsGroundLyingMoves() {
        let plan = generator.generate(SetupInput(feeling: .great, duration: 30, location: .outdoors))
        XCTAssertTrue(plan.items.allSatisfy { !$0.exercise.needsGroundLying })
        XCTAssertTrue(plan.excluded.contains { $0.reason.contains("lying or kneeling") })
        XCTAssertTrue(plan.explanation.contains { $0.contains("lie or kneel") })
        XCTAssertTrue(ExerciseLibrary.exercise("glute-bridge")?.needsGroundLying == true)
        XCTAssertTrue(ExerciseLibrary.exercise("side-leg-lift")?.needsGroundLying == true)
        XCTAssertTrue(ExerciseLibrary.exercise("knee-push-up")?.needsGroundLying == true)
        XCTAssertTrue(ExerciseLibrary.exercise("push-up")?.needsGroundLying == false)
        XCTAssertTrue(ExerciseLibrary.exercise("forearm-plank")?.needsGroundLying == false)
        XCTAssertTrue(ExerciseLibrary.exercise("mountain-climbers")?.needsGroundLying == false)

        let outdoor = SetupInput(feeling: .veryLow, duration: 30, location: .outdoors)
        XCTAssertNotNil(generator.exclusionReason(for: ExerciseLibrary.exercise("side-leg-lift")!, input: outdoor))
        XCTAssertNotNil(generator.exclusionReason(for: ExerciseLibrary.exercise("knee-push-up")!, input: outdoor))
        XCTAssertNil(generator.exclusionReason(for: ExerciseLibrary.exercise("push-up")!, input: outdoor))
        let easyOutdoor = generator.generate(outdoor)
        XCTAssertFalse(easyOutdoor.items.contains { $0.exerciseID == "side-leg-lift" || $0.exerciseID == "knee-push-up" })
        XCTAssertTrue(easyOutdoor.items.allSatisfy { !$0.exercise.needsGroundLying })
    }

    func testLegacyDormAndHotelDecodeAsQuietRoom() throws {
        let json = #"{"feeling":3,"duration":15,"location":"dorm","discomfort":[],"disabledCategories":[],"focus":[],"preferredExercises":[]}"#
        let input = try JSONDecoder().decode(SetupInput.self, from: Data(json.utf8))
        XCTAssertEqual(input.location, .quietRoom)
        let hotel = json.replacingOccurrences(of: "dorm", with: "hotel")
        let hotelInput = try JSONDecoder().decode(SetupInput.self, from: Data(hotel.utf8))
        XCTAssertEqual(hotelInput.location, .quietRoom)
    }

    func testKneeDiscomfortRemovesSquatsLungesJumps() {
        let plan = generator.generate(SetupInput(feeling: .good, duration: 30, discomfort: [.knees]))
        let ids = Set(plan.items.map(\.exerciseID))
        for banned in ["bodyweight-squat", "reverse-lunge", "jump-squat", "jumping-jacks", "split-squat", "wall-sit"] {
            XCTAssertFalse(ids.contains(banned), "\(banned) should be excluded for knees")
        }
        XCTAssertTrue(plan.mainItems.allSatisfy { !$0.exercise.stresses.contains(.knees) })
        XCTAssertTrue(plan.excluded.contains { $0.name == "Bodyweight squat" })
    }

    func testCategoryWithNothingEligibleFallsBack() {
        // Wrists rule out every push move → the push slot moves to another category with a notice.
        let plan = generator.generate(SetupInput(feeling: .okay, duration: 10, discomfort: [.wrists]))
        XCTAssertFalse(plan.mainItems.contains { $0.exercise.category == .push })
        XCTAssertFalse(plan.notices.isEmpty)
        XCTAssertEqual(plan.mainItems.count, 9)
    }

    // Step 5 — selection
    func testDifficultyMatchesLevel() {
        let easy = generator.generate(SetupInput(feeling: .veryLow, duration: 5))
        let hard = generator.generate(SetupInput(feeling: .great, duration: 5))
        let easyAvg = Double(easy.items.map { $0.exercise.level }.reduce(0, +)) / Double(easy.items.count)
        let hardAvg = Double(hard.items.map { $0.exercise.level }.reduce(0, +)) / Double(hard.items.count)
        XCTAssertLessThan(easyAvg, hardAvg)
    }

    func testAvoidsRepeatsWhenPossible() {
        let plan = generator.generate(SetupInput(feeling: .okay, duration: 15))
        let ids = plan.items.map(\.exerciseID)
        XCTAssertEqual(Set(ids).count, ids.count)
    }

    func testNoBackToBackRepeatsInLongWorkouts() {
        let plan = generator.generate(SetupInput(feeling: .okay, duration: 30, location: .quietRoom, discomfort: [.knees, .wrists]))
        for (a, b) in zip(plan.items, plan.items.dropFirst()) {
            XCTAssertNotEqual(a.exerciseID, b.exerciseID)
        }
    }

    // Step 6 — determinism
    func testSameInputSamePlan() {
        let input = SetupInput(feeling: .good, duration: 17, location: .quietRoom, discomfort: [.lowerBack, .shoulders])
        XCTAssertEqual(generator.generate(input), generator.generate(input))
    }

    // Replace
    func testAlternativesRespectLimits() {
        let plan = generator.generate(SetupInput(feeling: .okay, duration: 10, location: .quietRoom, discomfort: [.knees]))
        guard let item = plan.mainItems.first else { return XCTFail("empty plan") }
        let alts = generator.alternatives(for: item, in: plan)
        XCTAssertTrue(alts.allSatisfy { $0.category == item.exercise.category && !$0.isJumping && !$0.stresses.contains(.knees) })
    }

    // Feedback bias
    func testFeedbackAdjustsDifficulty() {
        let hard = Feedback(date: Date(), rating: .tooHard, discomfort: [], difficultyUsed: 3)
        let easy = Feedback(date: Date(), rating: .tooEasy, discomfort: [], difficultyUsed: 5)
        XCTAssertEqual(hard.suggestedNextDifficulty, 2)
        XCTAssertEqual(easy.suggestedNextDifficulty, 5)
    }

    func testStoreRemembersSetupAndFeedback() {
        let store = EmberStore(inMemory: true)
        store.rememberSetup(SetupInput(feeling: .good, duration: 20, location: .quietRoom))
        store.save(feedback: Feedback(date: Date(), rating: .tooHard, discomfort: [.knees], difficultyUsed: 4))
        let next = store.suggestedSetup()
        XCTAssertEqual(next.duration, 20)
        XCTAssertEqual(next.feeling, .okay)
        XCTAssertEqual(next.discomfort, [.knees])
    }

    func testStrengthMovesUseRepsAndHoldsStayTimed() {
        XCTAssertEqual(ExerciseLibrary.exercise("push-up")?.countsByReps, true)
        XCTAssertEqual(ExerciseLibrary.exercise("bodyweight-squat")?.countsByReps, true)
        XCTAssertEqual(ExerciseLibrary.exercise("glute-bridge")?.countsByReps, true)
        XCTAssertEqual(ExerciseLibrary.exercise("forearm-plank")?.countsByReps, false)
        XCTAssertEqual(ExerciseLibrary.exercise("wall-sit")?.countsByReps, false)
        XCTAssertEqual(ExerciseLibrary.exercise("jumping-jacks")?.countsByReps, false)
        XCTAssertEqual(ExerciseLibrary.exercise("knee-ease")?.countsByReps, false)
    }

    func testRepPrescriptionScalesWithDifficultyAndKeepsSixtySecondSlots() {
        let easyPush = ExerciseLibrary.exercise("wall-push-up")!
        let hardPush = ExerciseLibrary.exercise("decline-push-up")!
        XCTAssertEqual(WorkoutGenerator.reps(forDifficulty: 2, exercise: easyPush), 8)
        XCTAssertEqual(WorkoutGenerator.reps(forDifficulty: 5, exercise: easyPush), 12)
        XCTAssertGreaterThanOrEqual(WorkoutGenerator.reps(forDifficulty: 2, exercise: hardPush), 6)
        XCTAssertLessThan(WorkoutGenerator.reps(forDifficulty: 2, exercise: hardPush), 8)

        let plan = generator.generate(SetupInput(feeling: .okay, duration: 10))
        XCTAssertTrue(plan.items.allSatisfy { $0.totalSeconds == 60 })
        let repItems = plan.items.filter(\.isRepWork)
        XCTAssertFalse(repItems.isEmpty)
        XCTAssertTrue(repItems.allSatisfy { ($0.targetReps ?? 0) >= 6 })
        XCTAssertTrue(plan.items.filter { !$0.exercise.countsByReps }.allSatisfy { $0.targetReps == nil })
        XCTAssertTrue(plan.explanation.contains { $0.contains("reps") })
    }

    func testReplacingUpdatesRepTargets() {
        let plan = generator.generate(SetupInput(feeling: .okay, duration: 10))
        guard let item = plan.mainItems.first(where: { $0.exercise.category == .push }) else {
            return XCTFail("expected a push slot")
        }
        guard let plank = ExerciseLibrary.exercise("forearm-plank") else {
            return XCTFail("missing forearm-plank")
        }
        let timed = generator.replacing(item, with: plank, in: plan)
        let swapped = timed.items.first { $0.id == item.id }
        XCTAssertEqual(swapped?.exerciseID, "forearm-plank")
        XCTAssertNil(swapped?.targetReps)
        XCTAssertEqual(swapped?.totalSeconds, 60)

        guard let push = ExerciseLibrary.exercise("push-up") else {
            return XCTFail("missing push-up")
        }
        let counted = generator.replacing(timed.items.first { $0.id == item.id }!, with: push, in: timed)
        let restored = counted.items.first { $0.id == item.id }
        XCTAssertEqual(restored?.exerciseID, "push-up")
        XCTAssertEqual(restored?.targetReps, WorkoutGenerator.reps(forDifficulty: plan.input.difficulty, exercise: push))
    }
}

final class CoachAndScanTests: XCTestCase {

    func testCoachHandlesNegativeRequestsAndPoliteFollowUps() {
        let declined = IntentParser.parse("Please don't build a new workout. I only have 15 minutes.")
        XCTAssertFalse(declined.wantsWorkout)
        XCTAssertFalse(declined.canReviseWorkout)
        XCTAssertFalse(IntentParser.parse("Can you tell me why my legs feel tired after a workout?").canReviseWorkout)
        XCTAssertFalse(IntentParser.parse("Can you explain why my squat feels harder today?").asksForForm)
        XCTAssertFalse(IntentParser.parse("Instead, tell me a joke").canReviseWorkout)
        XCTAssertTrue(IntentParser.parse("Could you make it 8 minutes?").canReviseWorkout)
        XCTAssertTrue(IntentParser.parse("Can you build a workout before dinner?").wantsWorkout)
        XCTAssertFalse(IntentParser.parse("How do I delete my Body Scan results?").asksAboutScan)
        XCTAssertTrue(IntentParser.parse("What can I improve based on my Body Scan results?").asksAboutScan)
    }

    func testCoachSeparatesWorkoutRequestsFromAdviceAndStats() {
        let advice = [
            "How should I recover after a workout?",
            "What are the benefits of a 15-minute workout at home?",
            "How should I warm up for push-ups?",
            "Should I take a rest day after a hard session?",
            "When should I start training?",
        ]
        for question in advice {
            let intent = IntentParser.parse(question)
            XCTAssertFalse(intent.wantsWorkout, question)
            XCTAssertFalse(intent.canReviseWorkout, question)
        }
        XCTAssertFalse(IntentParser.parse("How should I warm up for push-ups?").asksForForm)
        XCTAssertTrue(IntentParser.parse("How many minutes did I exercise this week?").wantsStats)
        XCTAssertFalse(IntentParser.parse("Can you build a workout for this week?").wantsStats)
        for request in ["Can you build a workout for this week?", "Quick core workout, knees are sore",
                        "10 min in my dorm", "Something to loosen up after studying"] {
            XCTAssertTrue(IntentParser.parse(request).wantsWorkout, request)
        }
        XCTAssertFalse(IntentParser.parse("My last workout was fun").wantsWorkout)
    }

    @MainActor
    func testCoachDoesNotRevisePlanWhenAskedAboutRecovery() async {
        let coach = CoachAgent()
        let store = EmberStore(inMemory: true)
        await coach.send("Build a 15-minute workout", store: store)
        XCTAssertNotNil(coach.messages.last?.plan)
        await coach.send("How long should I rest after a 15-minute workout?", store: store)
        XCTAssertNil(coach.messages.last?.plan)
    }

    @MainActor
    func testCoachAnswersNutritionInsteadOfBuildingAnotherWorkout() async {
        let coach = CoachAgent()
        let store = EmberStore(inMemory: true)
        await coach.send("Build me a 15-minute workout", store: store)
        XCTAssertNotNil(coach.messages.last?.plan)

        let question = "What should I eat 30 minutes after a workout?"
        let intent = IntentParser.parse(question)
        XCTAssertTrue(intent.asksAboutNutrition)
        XCTAssertFalse(intent.wantsWorkout)
        await coach.send(question, store: store)
        XCTAssertNil(coach.messages.last?.plan)
        XCTAssertFalse(coach.messages.last?.text.isEmpty ?? true)
    }

    @MainActor
    func testCoachBuildsRevisedPlanUsingEarlierWorkoutDetails() async throws {
        let coach = CoachAgent()
        let store = EmberStore(inMemory: true)
        store.rememberSetup(SetupInput(discomfort: [.knees]))
        await coach.send("I have 15 minutes at home", store: store)
        await coach.send("My wrists are sore", store: store)
        let plan = try XCTUnwrap(coach.messages.last?.plan)
        XCTAssertEqual(plan.input.duration, 15)
        XCTAssertEqual(plan.input.location, .home)
        XCTAssertEqual(plan.input.discomfort, [.knees, .wrists])
        XCTAssertTrue(plan.mainItems.allSatisfy { $0.exercise.stresses.isDisjoint(with: [.knees, .wrists]) })

        await coach.send("Make it 8 minutes instead", store: store)
        XCTAssertEqual(coach.messages.last?.plan?.input.duration, 8)
        XCTAssertEqual(coach.messages.last?.plan?.input.discomfort, [.knees, .wrists])
    }

    @MainActor
    func testCoachSafetyTakesPriorityOverWorkoutAndFollowUp() async {
        let coach = CoachAgent()
        let store = EmberStore(inMemory: true)
        await coach.send("Build me a 10-minute workout. I feel dizzy.", store: store)
        XCTAssertNil(coach.messages.last?.plan)
        XCTAssertEqual(coach.messages.last?.text, CoachSafety.stop.reply)
        await coach.send("Make it 5 minutes instead", store: store)
        XCTAssertNil(coach.messages.last?.plan)
        XCTAssertEqual(coach.messages.last?.text, CoachSafety.stop.reply)
        await coach.send("I have chest pressure", store: store)
        XCTAssertEqual(coach.messages.last?.text, CoachSafety.emergency.reply)
    }

    @MainActor
    func testCoachUsesLibraryForFormEvenWhenWorkoutIsMentioned() async {
        let coach = CoachAgent()
        await coach.send("How do I do a wall push-up in this workout?", store: EmberStore(inMemory: true))
        XCTAssertNil(coach.messages.last?.plan)
        XCTAssertEqual(coach.messages.last?.exerciseID, "wall-push-up")
        XCTAssertTrue(coach.messages.last?.text.contains("Stand an arm's length from a wall.") == true)
    }

    func testCoachOnlyAddsScanFindingsToScanRequests() {
        let coach = CoachAgent()
        let store = EmberStore(inMemory: true)
        store.settings.name = "Private Profile Name"
        let metrics = ScanMetrics(shoulderTilt: 6, hipTilt: 1, headTilt: 2, reachLeft: 140, reachRight: 165,
                                  squatDepth: 0.2, kneeTracking: 0.7, lateralShift: 0.05, squatReps: 3)
        store.add(scan: BodyScanAnalyzer.result(for: metrics))

        XCTAssertFalse(IntentParser.parse("How does Body Scan work?").asksAboutScan)
        XCTAssertTrue(IntentParser.parse("What should I work on based on my Body Scan?").asksAboutScan)
        let general = coach.modelInstructions(store: store, includeScan: false)
        let scan = coach.modelInstructions(store: store, includeScan: true)
        let finding = ScanFinding.unevenShoulders.title.lowercased()
        XCTAssertFalse(general.contains(finding))
        XCTAssertTrue(scan.contains(finding))
        XCTAssertFalse(scan.contains(store.settings.name))
    }

    func testIntentParsing() {
        let i = IntentParser.parse("I have 15 minutes in my dorm, I'm tired and my knees hurt")
        XCTAssertEqual(i.minutes, 15)
        XCTAssertEqual(i.location, .quietRoom)
        XCTAssertEqual(i.feeling, .low)
        XCTAssertEqual(i.discomfort, [.knees])
        XCTAssertTrue(i.wantsWorkout)
    }

    func testIntentExerciseQuestion() {
        let i = IntentParser.parse("How do I do a wall push up?")
        XCTAssertEqual(i.exerciseID, "wall-push-up")
        XCTAssertFalse(i.wantsWorkout)
    }

    func testIntentUnderstandsGymAndOutdoors() {
        XCTAssertEqual(IntentParser.parse("20 minutes at the gym").location, .gym)
        XCTAssertEqual(IntentParser.parse("quick session in the park").location, .outdoors)
        XCTAssertEqual(IntentParser.parse("hotel room workout, 10 min").location, .quietRoom)
    }

    func testScanFindings() {
        let m = ScanMetrics(shoulderTilt: 6, hipTilt: 1, headTilt: 2, reachLeft: 140, reachRight: 165,
                            squatDepth: 0.2, kneeTracking: 0.7, lateralShift: 0.05, squatReps: 3)
        let r = BodyScanAnalyzer.result(for: m)
        XCTAssertTrue(r.findings.contains(.unevenShoulders))
        XCTAssertTrue(r.findings.contains(.unevenReach))
        XCTAssertTrue(r.findings.contains(.shallowSquat))
        XCTAssertTrue(r.findings.contains(.kneesCaving))
        XCTAssertFalse(r.findings.contains(.unevenHips))
        XCTAssertLessThan(r.score, 100)
        XCTAssertFalse(r.recommendedExerciseIDs.isEmpty)
        XCTAssertTrue(r.recommendedExerciseIDs.allSatisfy { ExerciseLibrary.exercise($0) != nil })
    }

    func testLibraryIsConsistent() {
        XCTAssertEqual(Set(ExerciseLibrary.all.map(\.id)).count, ExerciseLibrary.all.count, "duplicate ids")
        for area in BodyArea.allCases {
            XCTAssertNotNil(ExerciseLibrary.recovery(for: area), "no recovery for \(area)")
        }
        for cat in MovementCategory.allCases {
            XCTAssertFalse(ExerciseLibrary.regular(in: cat).isEmpty)
        }
    }
}

@MainActor
final class SessionPlayerTests: XCTestCase {

    func testRepWorkIgnoresTheTimerAndFinishesOnTheLastRep() {
        let plan = WorkoutGenerator().generate(SetupInput(feeling: .okay, duration: 5))
        guard let first = plan.items.first, first.isRepWork, first.restSeconds > 0 else {
            return XCTFail("expected a counted first exercise with rest")
        }
        let player = SessionPlayer(plan: plan)
        player.skipExercise()
        XCTAssertEqual(player.phase, .work)
        XCTAssertTrue(player.isRepWork)
        XCTAssertEqual(player.loggedReps, 0)
        let remaining = player.remaining
        player.tick()
        XCTAssertEqual(player.phase, .work)
        XCTAssertEqual(player.remaining, remaining)
        XCTAssertEqual(player.loggedReps, 0)

        for _ in 1..<player.targetReps {
            player.logRep()
        }
        XCTAssertEqual(player.phase, .work)
        XCTAssertEqual(player.loggedReps, player.targetReps - 1)
        player.logRep()
        XCTAssertEqual(player.phase, .rest)
        XCTAssertEqual(player.results.first?.status, .completed)
        XCTAssertEqual(player.results.first?.completedReps, first.targetReps)
    }

    func testFinishingASetEarlyRecordsTheRepsLogged() {
        let plan = WorkoutGenerator().generate(SetupInput(feeling: .okay, duration: 5))
        guard plan.items.first?.isRepWork == true else {
            return XCTFail("expected a counted first exercise")
        }
        let player = SessionPlayer(plan: plan)
        player.skipExercise()
        player.logRep()
        player.logRep()
        player.completeCurrentExercise()
        XCTAssertEqual(player.results.first?.status, .completed)
        XCTAssertEqual(player.results.first?.completedReps, 2)
    }

    private func countedPlan(exerciseID: String, targetReps: Int) -> WorkoutPlan {
        WorkoutPlan(
            input: SetupInput(),
            items: [
                PlanItem(id: 0, exerciseID: exerciseID, workSeconds: 40, restSeconds: 20,
                         isRecovery: false, reason: nil, targetReps: targetReps),
                PlanItem(id: 1, exerciseID: "wall-push-up", workSeconds: 40, restSeconds: 0,
                         isRecovery: false, reason: nil, targetReps: 8)
            ],
            explanation: [],
            excluded: [],
            notices: []
        )
    }

    /// Timed work fires `.halfway` once elapsed reaches `duration / 2`.
    /// Counted per-side sets use the same rule: at or after true halfway (4 of 7, 5 of 10).
    func testPerSideRepSetSaysSwitchSidesOnceAtHalfway() {
        XCTAssertEqual(ExerciseLibrary.exercise("reverse-lunge")?.perSide, true)
        let player = SessionPlayer(plan: countedPlan(exerciseID: "reverse-lunge", targetReps: 10))
        let speaker = CueSpeaker()
        speaker.voiceEnabled = false
        speaker.hapticsEnabled = false
        player.onEvent = { speaker.handle($0, player: player) }

        player.skipExercise()
        XCTAssertEqual(player.phase, .work)
        XCTAssertEqual(speaker.spoken.last, "Reverse lunge. Switch sides halfway. Go!")

        for _ in 1..<5 {
            player.logRep()
        }
        XCTAssertEqual(player.loggedReps, 4)
        XCTAssertFalse(speaker.spoken.contains("Switch sides."))

        player.logRep()
        XCTAssertEqual(player.loggedReps, 5)
        XCTAssertEqual(player.phase, .work)
        XCTAssertEqual(speaker.spoken.filter { $0 == "Switch sides." }.count, 1)

        for _ in 6..<10 {
            player.logRep()
        }
        XCTAssertEqual(player.loggedReps, 9)
        XCTAssertEqual(player.phase, .work)
        XCTAssertEqual(speaker.spoken.filter { $0 == "Switch sides." }.count, 1)

        player.logRep()
        XCTAssertEqual(player.phase, .rest)
        XCTAssertEqual(speaker.spoken.filter { $0 == "Switch sides." }.count, 1)
    }

    func testOddPerSideRepTargetCuesAfterTrueHalfway() {
        let player = SessionPlayer(plan: countedPlan(exerciseID: "reverse-lunge", targetReps: 7))
        var halfways = 0
        player.onEvent = { event in
            if case .halfway = event { halfways += 1 }
        }

        player.skipExercise()
        for _ in 1...3 { player.logRep() }
        XCTAssertEqual(halfways, 0)
        XCTAssertEqual(player.loggedReps, 3)

        player.logRep()
        XCTAssertEqual(player.loggedReps, 4)
        XCTAssertEqual(halfways, 1)
        XCTAssertEqual(player.phase, .work)

        for _ in 5...6 { player.logRep() }
        XCTAssertEqual(halfways, 1)
        player.logRep()
        XCTAssertEqual(player.phase, .rest)
        XCTAssertEqual(halfways, 1)
    }

    func testNonPerSideRepSetDoesNotSaySwitchSides() {
        XCTAssertEqual(ExerciseLibrary.exercise("push-up")?.perSide, false)
        let player = SessionPlayer(plan: countedPlan(exerciseID: "push-up", targetReps: 10))
        let speaker = CueSpeaker()
        speaker.voiceEnabled = false
        speaker.hapticsEnabled = false
        var halfways = 0
        player.onEvent = { event in
            if case .halfway = event { halfways += 1 }
            speaker.handle(event, player: player)
        }

        player.skipExercise()
        XCTAssertEqual(speaker.spoken.last, "Push-up. Go!")
        for _ in 1...10 {
            player.logRep()
        }
        XCTAssertEqual(player.phase, .rest)
        XCTAssertEqual(halfways, 0)
        XCTAssertFalse(speaker.spoken.contains("Switch sides."))
        XCTAssertFalse(speaker.spoken.contains("Halfway."))
    }

    func testTotalTimeIncludesActualTimeSpentOnRepWork() {
        let plan = WorkoutGenerator().generate(SetupInput(feeling: .okay, duration: 5))
        guard let first = plan.items.first, first.isRepWork else {
            return XCTFail("expected a counted first exercise")
        }
        var now = Date(timeIntervalSince1970: 10_000)
        let player = SessionPlayer(plan: plan, now: { now })
        player.skipExercise()
        XCTAssertEqual(player.phase, .work)
        XCTAssertTrue(player.isRepWork)

        now = now.addingTimeInterval(95)
        player.completeCurrentExercise()
        XCTAssertEqual(player.results.first?.status, .completed)
        XCTAssertEqual(player.results.first?.activeSeconds, 95)
        XCTAssertGreaterThan(player.results.first?.activeSeconds ?? 0, first.workSeconds)

        while player.phase != .finished {
            switch player.phase {
            case .getReady, .work:
                if player.isRepWork {
                    player.completeCurrentExercise()
                } else {
                    player.skipExercise()
                }
            case .rest:
                player.skipBreak()
            case .finished:
                break
            }
        }

        let session = player.makeSession()
        XCTAssertEqual(session.elapsedSeconds, 95)
        XCTAssertEqual(session.results.first?.activeSeconds, 95)
        XCTAssertGreaterThanOrEqual(session.activeSeconds, 95)

        let store = EmberStore(inMemory: true)
        store.record(session: session, plan: plan)
        XCTAssertEqual(store.activities.first?.minutes, 2)
        XCTAssertEqual(store.sessions.first?.elapsedSeconds, 95)
    }
}
