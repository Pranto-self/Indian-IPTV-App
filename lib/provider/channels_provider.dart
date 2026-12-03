import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../model/channel.dart';
import '../model/stream_source.dart';

class ChannelsProvider with ChangeNotifier {
  static const streamsCatalogUrl =
      'https://raw.githubusercontent.com/kananinirav/Indian-IPTV-App/refs/heads/master/data/streams.csv';

  // Add exact or partial channel names you want pinned at the top (case-insensitive)
  final List<String> pinnedChannelNames = [
    'Star Jalsha HD',
    'Zee Bangla HD',
    'Colors',
    'Sony Aath',
  ];

  List<Channel> channels = [];
  List<Channel> filteredChannels = [];

  Future<List<StreamSource>> fetchStreamSources() async {
    final response = await http.get(Uri.parse(streamsCatalogUrl));
    if (response.statusCode != 200) {
      throw Exception('Failed to load stream sources');
    }

    final sources = <StreamSource>[];
    final lines = response.body.split('\n');

    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.isEmpty || trimmed.toLowerCase().startsWith('name,')) {
        continue;
      }

      final commaIndex = trimmed.indexOf(',');
      if (commaIndex == -1) continue;

      final name = trimmed.substring(0, commaIndex).trim();
      final streamUrl = trimmed.substring(commaIndex + 1).trim();
      if (name.isNotEmpty && streamUrl.isNotEmpty) {
        sources.add(StreamSource(name: name, streamUrl: streamUrl));
      }
    }

    return sources;
  }

  Future<List<Channel>> fetchM3UFile(String sourceUrl) async {
    channels.clear();
    filteredChannels.clear();

    final response = await http.get(Uri.parse(sourceUrl));
    if (response.statusCode == 200) {
      final lines = response.body.split(RegExp(r'\r?\n'));

      String? name;
      String logoUrl = getDefaultLogoUrl();

      for (final rawLine in lines) {
        final line = rawLine.trim();
        if (line.isEmpty) continue;

        if (line.toLowerCase().startsWith('#extinf:')) {
          name = extractChannelName(line);
          logoUrl = extractLogoUrl(line) ?? getDefaultLogoUrl();
        } else if (!line.startsWith('#')) {
          final streamUrl = line;
          final finalName = (name != null && name.isNotEmpty)
              ? name
              : 'Channel ${channels.length + 1}';

          channels.add(
            Channel(
              name: finalName,
              logoUrl: logoUrl,
              streamUrl: streamUrl,
            ),
          );

          name = null;
          logoUrl = getDefaultLogoUrl();
        }
      }

      _sortPinnedChannelsFirst();
      filteredChannels = List.from(channels);
      notifyListeners();
      return channels;
    } else {
      throw Exception('Failed to load M3U file');
    }
  }

  int _pinPriority(String channelName) {
    final lowerName = channelName.toLowerCase().trim();
    for (int i = 0; i < pinnedChannelNames.length; i++) {
      final target = pinnedChannelNames[i].toLowerCase().trim();
      if (target.isNotEmpty && lowerName.contains(target)) {
        return i; // Lower number = higher at the top, respecting list order
      }
    }
    return pinnedChannelNames.length;
  }

  void _sortPinnedChannelsFirst() {
    channels.sort((a, b) => _pinPriority(a.name).compareTo(_pinPriority(b.name)));
  }

  String getDefaultLogoUrl() {
    return 'assets/images/tv-icon.png';
  }

  String? extractChannelName(String line) {
    final commaIndex = line.lastIndexOf(',');
    if (commaIndex == -1 || commaIndex == line.length - 1) {
      return null;
    }
    return line.substring(commaIndex + 1).trim();
  }

  String? extractLogoUrl(String line) {
    final match = RegExp(r'''tvg-logo=["']([^"']+)["']''', caseSensitive: false)
        .firstMatch(line);
    final candidate = match?.group(1)?.trim();
    if (candidate != null && isValidUrl(candidate)) {
      return candidate;
    }
    return null;
  }

  bool isValidUrl(String url) {
    final lower = url.toLowerCase();
    return lower.startsWith('https://') || lower.startsWith('http://');
  }

  List<Channel> filterChannels(String query) {
    final baseList = query.trim().isEmpty
        ? List<Channel>.from(channels)
        : channels
            .where((channel) =>
                channel.name.toLowerCase().contains(query.toLowerCase()))
            .toList();

    baseList.sort((a, b) => _pinPriority(a.name).compareTo(_pinPriority(b.name)));
    filteredChannels = baseList;
    notifyListeners();
    return filteredChannels;
  }
}
