class LiveConfig {
  String title;
  String? gameTag;
  String audience; // public | connected | community
  bool allowComments;
  String commentPermission; // everyone | connected
  bool allowReactions;
  bool allowViewerRequests;
  int squadSlots; // 0 = off, 2-4
  bool allowPolls;
  bool allowClips;
  bool notifyConnections;
  bool matureContent;
  bool saveReplay;

  LiveConfig({
    this.title = '',
    this.gameTag,
    this.audience = 'public',
    this.allowComments = true,
    this.commentPermission = 'everyone',
    this.allowReactions = true,
    this.allowViewerRequests = false,
    this.squadSlots = 0,
    this.allowPolls = true,
    this.allowClips = true,
    this.notifyConnections = true,
    this.matureContent = false,
    this.saveReplay = false,
  });

  LiveConfig copyWith() => LiveConfig(
        title: title,
        gameTag: gameTag,
        audience: audience,
        allowComments: allowComments,
        commentPermission: commentPermission,
        allowReactions: allowReactions,
        allowViewerRequests: allowViewerRequests,
        squadSlots: squadSlots,
        allowPolls: allowPolls,
        allowClips: allowClips,
        notifyConnections: notifyConnections,
        matureContent: matureContent,
        saveReplay: saveReplay,
      );
}