import '../../../core/models/club_item.dart';
import '../../../core/models/manager_item.dart';
import '../../../core/models/player_item.dart';
import 'auction_card.dart';
import 'squad_slot.dart';

enum MatchOpponentType { ai, passAndPlay, online }

enum RoundPhase {
  introCards,
  bidding,
  roundTransition, // 5-step single-platform animation on AUC-PLATFORM
  placePlayer,
  preMatchCardsAndTactics,
  simulating,
  finished,
}

enum RoundKind { player, manager, club }

enum AuctioneerPose { idle, point, raise, strike }

class AuctionState {
  final MatchOpponentType opponentType;
  final String playerName;
  final String opponentName;
  final int round; // 1..20
  final String roundTargetLabel; // e.g. 'GK', 'LB', 'هجوم (بديل)', 'المدرب', 'النادي'
  final RoundPhase phase;
  final int playerBudgetM;
  final int opponentBudgetM;
  final TeamSquad playerSquad;
  final TeamSquad opponentSquad;
  final List<AuctionCard> playerCards;
  final List<AuctionCard> opponentCards;

  // Current round items
  final PlayerItem? featuredPlayer;
  final PlayerItem? hiddenPlayer;
  final ManagerItem? featuredManager;
  final ManagerItem? hiddenManager;
  final ClubItem? featuredClub;
  final ClubItem? hiddenClub;

  // Current bidding state
  final int currentBidM;
  final bool? highestBidderIsPlayer;
  final bool isPlayersTurn;
  final bool hiddenRevealedToPlayer;
  final bool playerHandsBidding;
  final bool opponentBiddingPose;
  final AuctioneerPose auctioneerPose;
  final String auctioneerSpeech;
  final String? lastEventBanner;

  // Pending placement after 5-step transition animation
  final AcquiredPlayer? pendingPlayerToPlace;
  final bool playerWonLastRound;
  final int lastRoundPriceM;
  final int opponentLastRoundPriceM;
  final int playerBidsThisRound;
  final int opponentBidsThisRound;
  final bool playerBankrupt;
  final bool opponentBankrupt;
  final bool canSellReservePlayer;
  final Set<String> protectedPlayerIds;
  final Set<String> protectedOpponentPlayerIds;

  const AuctionState({
    required this.opponentType,
    required this.playerName,
    required this.opponentName,
    required this.round,
    required this.roundTargetLabel,
    required this.phase,
    required this.playerBudgetM,
    required this.opponentBudgetM,
    required this.playerSquad,
    required this.opponentSquad,
    required this.playerCards,
    required this.opponentCards,
    this.featuredPlayer,
    this.hiddenPlayer,
    this.featuredManager,
    this.hiddenManager,
    this.featuredClub,
    this.hiddenClub,
    this.currentBidM = 1,
    this.highestBidderIsPlayer,
    this.isPlayersTurn = true,
    this.hiddenRevealedToPlayer = false,
    this.playerHandsBidding = false,
    this.opponentBiddingPose = false,
    this.auctioneerPose = AuctioneerPose.idle,
    this.auctioneerSpeech = 'مين يفتح المزاد؟',
    this.lastEventBanner,
    this.pendingPlayerToPlace,
    this.playerWonLastRound = false,
    this.lastRoundPriceM = 0,
    this.opponentLastRoundPriceM = 0,
    this.playerBidsThisRound = 0,
    this.opponentBidsThisRound = 0,
    this.playerBankrupt = false,
    this.opponentBankrupt = false,
    this.canSellReservePlayer = false,
    this.protectedPlayerIds = const {},
    this.protectedOpponentPlayerIds = const {},
  });

  RoundKind get roundKind {
    if (round <= 18) return RoundKind.player;
    if (round == 19) return RoundKind.manager;
    return RoundKind.club;
  }

  AuctionState copyWith({
    int? round,
    String? roundTargetLabel,
    RoundPhase? phase,
    int? playerBudgetM,
    int? opponentBudgetM,
    TeamSquad? playerSquad,
    TeamSquad? opponentSquad,
    List<AuctionCard>? playerCards,
    List<AuctionCard>? opponentCards,
    PlayerItem? featuredPlayer,
    PlayerItem? hiddenPlayer,
    ManagerItem? featuredManager,
    ManagerItem? hiddenManager,
    ClubItem? featuredClub,
    ClubItem? hiddenClub,
    int? currentBidM,
    bool? highestBidderIsPlayer,
    bool clearHighestBidder = false,
    bool? isPlayersTurn,
    bool? hiddenRevealedToPlayer,
    bool? playerHandsBidding,
    bool? opponentBiddingPose,
    AuctioneerPose? auctioneerPose,
    String? auctioneerSpeech,
    String? lastEventBanner,
    bool clearBanner = false,
    AcquiredPlayer? pendingPlayerToPlace,
    bool clearPendingPlayer = false,
    bool? playerWonLastRound,
    int? lastRoundPriceM,
    int? opponentLastRoundPriceM,
    int? playerBidsThisRound,
    int? opponentBidsThisRound,
    bool? playerBankrupt,
    bool? opponentBankrupt,
    bool? canSellReservePlayer,
    Set<String>? protectedPlayerIds,
    Set<String>? protectedOpponentPlayerIds,
  }) {
    return AuctionState(
      opponentType: opponentType,
      playerName: playerName,
      opponentName: opponentName,
      round: round ?? this.round,
      roundTargetLabel: roundTargetLabel ?? this.roundTargetLabel,
      phase: phase ?? this.phase,
      playerBudgetM: playerBudgetM ?? this.playerBudgetM,
      opponentBudgetM: opponentBudgetM ?? this.opponentBudgetM,
      playerSquad: playerSquad ?? this.playerSquad,
      opponentSquad: opponentSquad ?? this.opponentSquad,
      playerCards: playerCards ?? this.playerCards,
      opponentCards: opponentCards ?? this.opponentCards,
      featuredPlayer: featuredPlayer ?? this.featuredPlayer,
      hiddenPlayer: hiddenPlayer ?? this.hiddenPlayer,
      featuredManager: featuredManager ?? this.featuredManager,
      hiddenManager: hiddenManager ?? this.hiddenManager,
      featuredClub: featuredClub ?? this.featuredClub,
      hiddenClub: hiddenClub ?? this.hiddenClub,
      currentBidM: currentBidM ?? this.currentBidM,
      highestBidderIsPlayer:
          clearHighestBidder ? null : (highestBidderIsPlayer ?? this.highestBidderIsPlayer),
      isPlayersTurn: isPlayersTurn ?? this.isPlayersTurn,
      hiddenRevealedToPlayer: hiddenRevealedToPlayer ?? this.hiddenRevealedToPlayer,
      playerHandsBidding: playerHandsBidding ?? this.playerHandsBidding,
      opponentBiddingPose: opponentBiddingPose ?? this.opponentBiddingPose,
      auctioneerPose: auctioneerPose ?? this.auctioneerPose,
      auctioneerSpeech: auctioneerSpeech ?? this.auctioneerSpeech,
      lastEventBanner: clearBanner ? null : (lastEventBanner ?? this.lastEventBanner),
      pendingPlayerToPlace:
          clearPendingPlayer ? null : (pendingPlayerToPlace ?? this.pendingPlayerToPlace),
      playerWonLastRound: playerWonLastRound ?? this.playerWonLastRound,
      lastRoundPriceM: lastRoundPriceM ?? this.lastRoundPriceM,
      opponentLastRoundPriceM:
          opponentLastRoundPriceM ?? this.opponentLastRoundPriceM,
      playerBidsThisRound: playerBidsThisRound ?? this.playerBidsThisRound,
      opponentBidsThisRound:
          opponentBidsThisRound ?? this.opponentBidsThisRound,
      playerBankrupt: playerBankrupt ?? this.playerBankrupt,
      opponentBankrupt: opponentBankrupt ?? this.opponentBankrupt,
      canSellReservePlayer: canSellReservePlayer ?? this.canSellReservePlayer,
      protectedPlayerIds: protectedPlayerIds ?? this.protectedPlayerIds,
      protectedOpponentPlayerIds:
          protectedOpponentPlayerIds ?? this.protectedOpponentPlayerIds,
    );
  }
}
