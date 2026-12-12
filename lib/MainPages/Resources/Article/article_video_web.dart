import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;

Widget articleVideoEmbed(String id, int startSeconds) =>
    HtmlElementView.fromTagName(
      tagName: 'iframe',
      onElementCreated: (element) {
        final frame = element as web.HTMLIFrameElement;
        final origin = Uri.base.origin;
        frame
          ..src = Uri.https('www.youtube-nocookie.com', '/embed/$id', {
            'autoplay': '0',
            'playsinline': '1',
            'start': '$startSeconds',
            if (origin.startsWith('http')) 'origin': origin,
          }).toString()
          ..title = 'YouTube video player'
          ..referrerPolicy = 'strict-origin-when-cross-origin'
          ..allow = 'encrypted-media; picture-in-picture; fullscreen'
          ..setAttribute('allowfullscreen', '');
        frame.style
          ..width = '100%'
          ..height = '100%'
          ..border = '0';
      },
    );
