import 'dart:math';
import '../models/image_item.dart';

class FFmpegAnimationFilterBuilder {
  static String buildSafeBaseFilter({
    required ImageItem item,
    required int width,
    required int height,
    bool transparentBg = false,
  }) {
    final t = item.transform;
    final evenW = width & ~1;
    final evenH = height & ~1;
    final sW = ((evenW * t.scaleX).round().clamp(16, evenW * 5)) & ~1;
    final sH = ((evenH * t.scaleY).round().clamp(16, evenH * 5)) & ~1;
    final offX = (t.positionX * evenW * 0.5).round();
    final offY = (t.positionY * evenH * 0.5).round();
    final xExpr = offX != 0 ? 'max(0,min(ow-iw,(ow-iw)/2+$offX))' : '(ow-iw)/2';
    final yExpr = offY != 0 ? 'max(0,min(oh-ih,(oh-ih)/2+$offY))' : '(oh-ih)/2';
    final padColor = transparentBg ? 'black@0.0' : 'black';
    final pixFmt = transparentBg ? 'yuva420p' : 'yuv420p';
    final filters = <String>[
      'scale=$sW:$sH:force_original_aspect_ratio=decrease',
      "crop='min(iw,$evenW)':'min(ih,$evenH)':'(iw-min(iw,$evenW))/2':'(ih-min(ih,$evenH))/2'",
      'pad=$evenW:$evenH:$xExpr:$yExpr:color=$padColor',
      'setsar=1',
      'format=$pixFmt',
    ];
    if (t.rotation != 0) {
      filters.add('rotate=${t.rotation}:ow=$evenW:oh=$evenH:c=$padColor');
    }

    return filters.join(',');
  }

  static String buildClipFilter({
    required ImageItem item,
    required int width,
    required int height,
    int fps = 30,
    bool transparentBg = false,
  }) {
    final evenW = width & ~1;
    final evenH = height & ~1;
    final t = item.transform;
    final isScaledDownVideo = item.isVideo && (t.scaleX < 0.99 || t.scaleY < 0.99);
    final cropW = isScaledDownVideo ? (((evenW * t.scaleX).round().clamp(16, evenW)) & ~1) : evenW;
    final cropH = isScaledDownVideo ? (((evenH * t.scaleY).round().clamp(16, evenH)) & ~1) : evenH;
    final rotColor = transparentBg ? 'black@0.0' : 'black';
    final pixFmt = transparentBg ? 'yuva420p' : 'yuv420p';
    final filters = <String>[
      if (isScaledDownVideo) ...[
        'scale=$cropW:$cropH:force_original_aspect_ratio=decrease',
        'pad=$cropW:$cropH:(ow-iw)/2:(oh-ih)/2:color=$rotColor',
        'setsar=1',
        'format=$pixFmt',
      ] else
        buildSafeBaseFilter(
          item: item,
          width: evenW,
          height: evenH,
          transparentBg: transparentBg,
        ),
    ];

    final durSec = max(0.2, item.durationMs / 1000.0);
    // Track whether a zoompan/crop motion filter was already emitted so we never
    // stack multiple zoompan filters (which breaks PTS/FPS in FFmpeg).
    bool hasMotionFilter = false;

    void addZoomOrCrop({
      required String imageZoompan,
      required String videoScaleCrop,
    }) {
      if (hasMotionFilter) return;
      hasMotionFilter = true;
      if (item.isVideo || item.isColorBackground) {
        // Video and color streams use fast scale+crop with `t` instead
        // of zoompan (zoompan with d=1 on live streams is slow and error-prone).
        filters.add(
          isScaledDownVideo
              ? videoScaleCrop
                  .replaceAll('$evenW', '$cropW')
                  .replaceAll('$evenH', '$cropH')
              : videoScaleCrop,
        );
      } else {
        filters.add(imageZoompan);
      }
    }

    for (final anim in item.animations) {
      final aSec = (anim.durationMs / 1000.0).clamp(0.1, durSec);
      final stOut = max(0.0, durSec - aSec);
      final aSecStr = aSec.toStringAsFixed(3);
      final stOutStr = stOut.toStringAsFixed(3);
      final durStr = durSec.toStringAsFixed(3);

      // Resolve effective preset when direction != 'center'.
      String effectivePreset = anim.presetId;
      if (anim.direction != 'center') {
        const dirCap = {'left': 'Left', 'right': 'Right', 'top': 'Top', 'bottom': 'Bottom'};
        final cap = dirCap[anim.direction];
        if (cap != null) {
          if (anim.presetId.startsWith('slideIn')) {
            effectivePreset = 'slideIn$cap';
          } else if (anim.presetId.startsWith('slideOut')) {
            effectivePreset = 'slideOut$cap';
          } else if (anim.presetId.startsWith('move')) {
            effectivePreset = anim.direction == 'top'
                ? 'moveUp'
                : (anim.direction == 'bottom' ? 'moveDown' : 'move$cap');
          } else {
            // Directional pan/slide combined with the preset animation
            final slidePreset = anim.isExit && !anim.isEntrance ? 'slideOut$cap' : 'slideIn$cap';
            switch (slidePreset) {
              case 'slideInLeft':
                addZoomOrCrop(
                  imageZoompan: "zoompan=z=1.12:x='(iw-iw/zoom)*(min(1.0,on/($fps*$aSecStr)))':y='(ih-ih/zoom)/2':d=1:s=${evenW}x$evenH:fps=$fps",
                  videoScaleCrop: "scale=trunc(iw*1.12/2)*2:trunc(ih*1.12/2)*2,crop=$evenW:$evenH:x='(iw-$evenW)*(1.0-min(1,t/$aSecStr))':y='(ih-$evenH)/2'",
                );
                break;
              case 'slideInRight':
                addZoomOrCrop(
                  imageZoompan: "zoompan=z=1.12:x='(iw-iw/zoom)*(1.0-min(1.0,on/($fps*$aSecStr)))':y='(ih-ih/zoom)/2':d=1:s=${evenW}x$evenH:fps=$fps",
                  videoScaleCrop: "scale=trunc(iw*1.12/2)*2:trunc(ih*1.12/2)*2,crop=$evenW:$evenH:x='(iw-$evenW)*min(1,t/$aSecStr)':y='(ih-$evenH)/2'",
                );
                break;
              case 'slideInTop':
                addZoomOrCrop(
                  imageZoompan: "zoompan=z=1.12:x='(iw-iw/zoom)/2':y='(ih-ih/zoom)*(min(1.0,on/($fps*$aSecStr)))':d=1:s=${evenW}x$evenH:fps=$fps",
                  videoScaleCrop: "scale=trunc(iw*1.12/2)*2:trunc(ih*1.12/2)*2,crop=$evenW:$evenH:x='(iw-$evenW)/2':y='(ih-$evenH)*(1.0-min(1,t/$aSecStr))'",
                );
                break;
              case 'slideInBottom':
                addZoomOrCrop(
                  imageZoompan: "zoompan=z=1.12:x='(iw-iw/zoom)/2':y='(ih-ih/zoom)*(1.0-min(1.0,on/($fps*$aSecStr)))':d=1:s=${evenW}x$evenH:fps=$fps",
                  videoScaleCrop: "scale=trunc(iw*1.12/2)*2:trunc(ih*1.12/2)*2,crop=$evenW:$evenH:x='(iw-$evenW)/2':y='(ih-$evenH)*min(1,t/$aSecStr)'",
                );
                break;
              case 'slideOutLeft':
                addZoomOrCrop(
                  imageZoompan: "zoompan=z=1.12:x='if(gte(on,$fps*$stOutStr),(iw-iw/zoom)*(1.0-(on-$fps*$stOutStr)/($fps*$aSecStr)),(iw-iw/zoom)/2)':y='(ih-ih/zoom)/2':d=1:s=${evenW}x$evenH:fps=$fps",
                  videoScaleCrop: "scale=trunc(iw*1.12/2)*2:trunc(ih*1.12/2)*2,crop=$evenW:$evenH:x='if(gte(t,$stOutStr),(iw-$evenW)*min(1,(t-$stOutStr)/$aSecStr),(iw-$evenW)/2)':y='(ih-$evenH)/2'",
                );
                break;
              case 'slideOutRight':
                addZoomOrCrop(
                  imageZoompan: "zoompan=z=1.12:x='if(gte(on,$fps*$stOutStr),(iw-iw/zoom)*((on-$fps*$stOutStr)/($fps*$aSecStr)),(iw-iw/zoom)/2)':y='(ih-ih/zoom)/2':d=1:s=${evenW}x$evenH:fps=$fps",
                  videoScaleCrop: "scale=trunc(iw*1.12/2)*2:trunc(ih*1.12/2)*2,crop=$evenW:$evenH:x='if(gte(t,$stOutStr),(iw-$evenW)*(1.0-min(1,(t-$stOutStr)/$aSecStr)),(iw-$evenW)/2)':y='(ih-$evenH)/2'",
                );
                break;
              case 'slideOutTop':
                addZoomOrCrop(
                  imageZoompan: "zoompan=z=1.12:x='(iw-iw/zoom)/2':y='if(gte(on,$fps*$stOutStr),(ih-ih/zoom)*(1.0-(on-$fps*$stOutStr)/($fps*$aSecStr)),(ih-ih/zoom)/2)':d=1:s=${evenW}x$evenH:fps=$fps",
                  videoScaleCrop: "scale=trunc(iw*1.12/2)*2:trunc(ih*1.12/2)*2,crop=$evenW:$evenH:x='(iw-$evenW)/2':y='if(gte(t,$stOutStr),(ih-$evenH)*min(1,(t-$stOutStr)/$aSecStr),(ih-$evenH)/2)'",
                );
                break;
              case 'slideOutBottom':
                addZoomOrCrop(
                  imageZoompan: "zoompan=z=1.12:x='(iw-iw/zoom)/2':y='if(gte(on,$fps*$stOutStr),(ih-ih/zoom)*((on-$fps*$stOutStr)/($fps*$aSecStr)),(ih-ih/zoom)/2)':d=1:s=${evenW}x$evenH:fps=$fps",
                  videoScaleCrop: "scale=trunc(iw*1.12/2)*2:trunc(ih*1.12/2)*2,crop=$evenW:$evenH:x='(iw-$evenW)/2':y='if(gte(t,$stOutStr),(ih-$evenH)*(1.0-min(1,(t-$stOutStr)/$aSecStr)),(ih-$evenH)/2)'",
                );
                break;
            }
          }
        }
      }

      switch (effectivePreset) {
        case 'fadeIn':
        case 'softFadeInOut':
          if (anim.isEntrance) filters.add('fade=t=in:st=0:d=$aSecStr');
          if (anim.isExit) filters.add('fade=t=out:st=$stOutStr:d=$aSecStr');
          break;
        case 'fadeOut':
          filters.add('fade=t=out:st=$stOutStr:d=$aSecStr');
          break;
        case 'zoomIn':
          addZoomOrCrop(
            imageZoompan: "zoompan=z='min(1.25,1.0+0.25*on/($fps*$durStr))':x='(iw-iw/zoom)/2':y='(ih-ih/zoom)/2':d=1:s=${evenW}x$evenH:fps=$fps",
            videoScaleCrop: "scale=trunc(iw*1.20/2)*2:trunc(ih*1.20/2)*2,crop=$evenW:$evenH:x='(iw-$evenW)/2':y='(ih-$evenH)/2'",
          );
          if (anim.isEntrance) filters.add('fade=t=in:st=0:d=$aSecStr');
          if (anim.isExit) filters.add('fade=t=out:st=$stOutStr:d=$aSecStr');
          break;
        case 'zoomOutEntrance':
          addZoomOrCrop(
            imageZoompan: "zoompan=z='max(1.0,1.30-0.30*on/($fps*$aSecStr))':x='(iw-iw/zoom)/2':y='(ih-ih/zoom)/2':d=1:s=${evenW}x$evenH:fps=$fps",
            videoScaleCrop: "scale=trunc(iw*1.20/2)*2:trunc(ih*1.20/2)*2,crop=$evenW:$evenH:x='(iw-$evenW)/2':y='(ih-$evenH)/2'",
          );
          if (anim.isEntrance) filters.add('fade=t=in:st=0:d=$aSecStr');
          if (anim.isExit) filters.add('fade=t=out:st=$stOutStr:d=$aSecStr');
          break;
        case 'slowZoomIn':
        case 'kenBurnsPanZoom':
          addZoomOrCrop(
            imageZoompan: "zoompan=z='min(1.18,1.0+0.18*on/($fps*$durStr))':x='(iw-iw/zoom)/2':y='(ih-ih/zoom)/2':d=1:s=${evenW}x$evenH:fps=$fps",
            videoScaleCrop: "scale=trunc(iw*1.16/2)*2:trunc(ih*1.16/2)*2,crop=$evenW:$evenH:x='(iw-$evenW)*(0.3+0.4*min(1,t/$durStr))':y='(ih-$evenH)/2'",
          );
          break;
        case 'zoomOutExit':
          addZoomOrCrop(
            imageZoompan: "zoompan=z='if(gte(on,$fps*$stOutStr),max(1.0,1.25-0.25*(on-$fps*$stOutStr)/($fps*$aSecStr)),1.25)':x='(iw-iw/zoom)/2':y='(ih-ih/zoom)/2':d=1:s=${evenW}x$evenH:fps=$fps",
            videoScaleCrop: "scale=trunc(iw*1.15/2)*2:trunc(ih*1.15/2)*2,crop=$evenW:$evenH:x='(iw-$evenW)/2':y='(ih-$evenH)/2'",
          );
          filters.add('fade=t=out:st=$stOutStr:d=$aSecStr');
          break;
        case 'slowZoomOut':
          addZoomOrCrop(
            imageZoompan: "zoompan=z='max(1.0,1.18-0.18*on/($fps*$durStr))':x='(iw-iw/zoom)/2':y='(ih-ih/zoom)/2':d=1:s=${evenW}x$evenH:fps=$fps",
            videoScaleCrop: "scale=trunc(iw*1.16/2)*2:trunc(ih*1.16/2)*2,crop=$evenW:$evenH:x='(iw-$evenW)*(0.7-0.4*min(1,t/$durStr))':y='(ih-$evenH)/2'",
          );
          break;
        case 'shrinkOut':
          addZoomOrCrop(
            imageZoompan: "zoompan=z='if(gte(on,$fps*$stOutStr),max(0.1,1.0-(on-$fps*$stOutStr)/($fps*$aSecStr)),1.0)':x='(iw-iw/zoom)/2':y='(ih-ih/zoom)/2':d=1:s=${evenW}x$evenH:fps=$fps",
            videoScaleCrop: "fade=t=out:st=$stOutStr:d=$aSecStr",
          );
          if (!item.isVideo) filters.add('fade=t=out:st=$stOutStr:d=$aSecStr');
          break;
        case 'pulseZoom':
        case 'heartbeat':
          addZoomOrCrop(
            imageZoompan: "zoompan=z='1.0+0.06*sin(2*PI*on/($fps*1.5))':x='(iw-iw/zoom)/2':y='(ih-ih/zoom)/2':d=1:s=${evenW}x$evenH:fps=$fps",
            videoScaleCrop: "scale=trunc(iw*1.08/2)*2:trunc(ih*1.08/2)*2,crop=$evenW:$evenH:x='(iw-$evenW)/2':y='(ih-$evenH)/2'",
          );
          break;
        case 'bounceIn':
        case 'popIn':
        case 'attentionPop':
          addZoomOrCrop(
            imageZoompan: "zoompan=z='min(1.15,0.88+0.27*on/($fps*$aSecStr))':x='(iw-iw/zoom)/2':y='(ih-ih/zoom)/2':d=1:s=${evenW}x$evenH:fps=$fps",
            videoScaleCrop: "scale=trunc(iw*1.10/2)*2:trunc(ih*1.10/2)*2,crop=$evenW:$evenH:x='(iw-$evenW)/2':y='(ih-$evenH)/2'",
          );
          if (anim.isEntrance) filters.add('fade=t=in:st=0:d=$aSecStr');
          if (anim.isExit) filters.add('fade=t=out:st=$stOutStr:d=$aSecStr');
          break;
        case 'slideInLeft':
          addZoomOrCrop(
            imageZoompan: "zoompan=z=1.12:x='(iw-iw/zoom)*(min(1.0,on/($fps*$aSecStr)))':y='(ih-ih/zoom)/2':d=1:s=${evenW}x$evenH:fps=$fps",
            videoScaleCrop: "scale=trunc(iw*1.12/2)*2:trunc(ih*1.12/2)*2,crop=$evenW:$evenH:x='(iw-$evenW)*(1.0-min(1,t/$aSecStr))':y='(ih-$evenH)/2'",
          );
          if (anim.isEntrance) filters.add('fade=t=in:st=0:d=$aSecStr');
          if (anim.isExit) filters.add('fade=t=out:st=$stOutStr:d=$aSecStr');
          break;
        case 'slideInRight':
          addZoomOrCrop(
            imageZoompan: "zoompan=z=1.12:x='(iw-iw/zoom)*(1.0-min(1.0,on/($fps*$aSecStr)))':y='(ih-ih/zoom)/2':d=1:s=${evenW}x$evenH:fps=$fps",
            videoScaleCrop: "scale=trunc(iw*1.12/2)*2:trunc(ih*1.12/2)*2,crop=$evenW:$evenH:x='(iw-$evenW)*min(1,t/$aSecStr)':y='(ih-$evenH)/2'",
          );
          if (anim.isEntrance) filters.add('fade=t=in:st=0:d=$aSecStr');
          if (anim.isExit) filters.add('fade=t=out:st=$stOutStr:d=$aSecStr');
          break;
        case 'slideInTop':
          addZoomOrCrop(
            imageZoompan: "zoompan=z=1.12:x='(iw-iw/zoom)/2':y='(ih-ih/zoom)*(min(1.0,on/($fps*$aSecStr)))':d=1:s=${evenW}x$evenH:fps=$fps",
            videoScaleCrop: "scale=trunc(iw*1.12/2)*2:trunc(ih*1.12/2)*2,crop=$evenW:$evenH:x='(iw-$evenW)/2':y='(ih-$evenH)*(1.0-min(1,t/$aSecStr))'",
          );
          if (anim.isEntrance) filters.add('fade=t=in:st=0:d=$aSecStr');
          if (anim.isExit) filters.add('fade=t=out:st=$stOutStr:d=$aSecStr');
          break;
        case 'slideInBottom':
          addZoomOrCrop(
            imageZoompan: "zoompan=z=1.12:x='(iw-iw/zoom)/2':y='(ih-ih/zoom)*(1.0-min(1.0,on/($fps*$aSecStr)))':d=1:s=${evenW}x$evenH:fps=$fps",
            videoScaleCrop: "scale=trunc(iw*1.12/2)*2:trunc(ih*1.12/2)*2,crop=$evenW:$evenH:x='(iw-$evenW)/2':y='(ih-$evenH)*min(1,t/$aSecStr)'",
          );
          if (anim.isEntrance) filters.add('fade=t=in:st=0:d=$aSecStr');
          if (anim.isExit) filters.add('fade=t=out:st=$stOutStr:d=$aSecStr');
          break;
        case 'slideOutLeft':
          addZoomOrCrop(
            imageZoompan: "zoompan=z=1.12:x='if(gte(on,$fps*$stOutStr),(iw-iw/zoom)*(1.0-(on-$fps*$stOutStr)/($fps*$aSecStr)),(iw-iw/zoom)/2)':y='(ih-ih/zoom)/2':d=1:s=${evenW}x$evenH:fps=$fps",
            videoScaleCrop: "scale=trunc(iw*1.12/2)*2:trunc(ih*1.12/2)*2,crop=$evenW:$evenH:x='if(gte(t,$stOutStr),(iw-$evenW)*min(1,(t-$stOutStr)/$aSecStr),(iw-$evenW)/2)':y='(ih-$evenH)/2'",
          );
          filters.add('fade=t=out:st=$stOutStr:d=$aSecStr');
          break;
        case 'slideOutRight':
          addZoomOrCrop(
            imageZoompan: "zoompan=z=1.12:x='if(gte(on,$fps*$stOutStr),(iw-iw/zoom)*((on-$fps*$stOutStr)/($fps*$aSecStr)),(iw-iw/zoom)/2)':y='(ih-ih/zoom)/2':d=1:s=${evenW}x$evenH:fps=$fps",
            videoScaleCrop: "scale=trunc(iw*1.12/2)*2:trunc(ih*1.12/2)*2,crop=$evenW:$evenH:x='if(gte(t,$stOutStr),(iw-$evenW)*(1.0-min(1,(t-$stOutStr)/$aSecStr)),(iw-$evenW)/2)':y='(ih-$evenH)/2'",
          );
          filters.add('fade=t=out:st=$stOutStr:d=$aSecStr');
          break;
        case 'slideOutTop':
          addZoomOrCrop(
            imageZoompan: "zoompan=z=1.12:x='(iw-iw/zoom)/2':y='if(gte(on,$fps*$stOutStr),(ih-ih/zoom)*(1.0-(on-$fps*$stOutStr)/($fps*$aSecStr)),(ih-ih/zoom)/2)':d=1:s=${evenW}x$evenH:fps=$fps",
            videoScaleCrop: "scale=trunc(iw*1.12/2)*2:trunc(ih*1.12/2)*2,crop=$evenW:$evenH:x='(iw-$evenW)/2':y='if(gte(t,$stOutStr),(ih-$evenH)*min(1,(t-$stOutStr)/$aSecStr),(ih-$evenH)/2)'",
          );
          filters.add('fade=t=out:st=$stOutStr:d=$aSecStr');
          break;
        case 'slideOutBottom':
          addZoomOrCrop(
            imageZoompan: "zoompan=z=1.12:x='(iw-iw/zoom)/2':y='if(gte(on,$fps*$stOutStr),(ih-ih/zoom)*((on-$fps*$stOutStr)/($fps*$aSecStr)),(ih-ih/zoom)/2)':d=1:s=${evenW}x$evenH:fps=$fps",
            videoScaleCrop: "scale=trunc(iw*1.12/2)*2:trunc(ih*1.12/2)*2,crop=$evenW:$evenH:x='(iw-$evenW)/2':y='if(gte(t,$stOutStr),(ih-$evenH)*(1.0-min(1,(t-$stOutStr)/$aSecStr)),(ih-$evenH)/2)'",
          );
          filters.add('fade=t=out:st=$stOutStr:d=$aSecStr');
          break;
        case 'moveLeft':
        case 'smoothSway':
          addZoomOrCrop(
            imageZoompan: "zoompan=z=1.15:x='(iw-iw/zoom)*(1.0-on/($fps*$durStr))':y='(ih-ih/zoom)/2':d=1:s=${evenW}x$evenH:fps=$fps",
            videoScaleCrop: "scale=trunc(iw*1.15/2)*2:trunc(ih*1.15/2)*2,crop=$evenW:$evenH:x='(iw-$evenW)*min(1,t/$durStr)':y='(ih-$evenH)/2'",
          );
          break;
        case 'moveRight':
          addZoomOrCrop(
            imageZoompan: "zoompan=z=1.15:x='(iw-iw/zoom)*(on/($fps*$durStr))':y='(ih-ih/zoom)/2':d=1:s=${evenW}x$evenH:fps=$fps",
            videoScaleCrop: "scale=trunc(iw*1.15/2)*2:trunc(ih*1.15/2)*2,crop=$evenW:$evenH:x='(iw-$evenW)*(1.0-min(1,t/$durStr))':y='(ih-$evenH)/2'",
          );
          break;
        case 'moveUp':
        case 'floatBob':
          addZoomOrCrop(
            imageZoompan: "zoompan=z=1.15:x='(iw-iw/zoom)/2':y='(ih-ih/zoom)*(1.0-on/($fps*$durStr))':d=1:s=${evenW}x$evenH:fps=$fps",
            videoScaleCrop: "scale=trunc(iw*1.15/2)*2:trunc(ih*1.15/2)*2,crop=$evenW:$evenH:x='(iw-$evenW)/2':y='(ih-$evenH)*min(1,t/$durStr)'",
          );
          break;
        case 'moveDown':
          addZoomOrCrop(
            imageZoompan: "zoompan=z=1.15:x='(iw-iw/zoom)/2':y='(ih-ih/zoom)*(on/($fps*$durStr))':d=1:s=${evenW}x$evenH:fps=$fps",
            videoScaleCrop: "scale=trunc(iw*1.15/2)*2:trunc(ih*1.15/2)*2,crop=$evenW:$evenH:x='(iw-$evenW)/2':y='(ih-$evenH)*(1.0-min(1,t/$durStr))'",
          );
          break;
        case 'drift':
          addZoomOrCrop(
            imageZoompan: "zoompan=z='1.06+0.06*on/($fps*$durStr)':x='(iw-iw/zoom)*(0.2+0.6*on/($fps*$durStr))':y='(ih-ih/zoom)*(0.2+0.6*on/($fps*$durStr))':d=1:s=${evenW}x$evenH:fps=$fps",
            videoScaleCrop: "scale=trunc(iw*1.12/2)*2:trunc(ih*1.12/2)*2,crop=$evenW:$evenH:x='(iw-$evenW)*(0.2+0.6*min(1,t/$durStr))':y='(ih-$evenH)*(0.2+0.6*min(1,t/$durStr))'",
          );
          break;
        case 'shake':
        case 'jiggle':
          addZoomOrCrop(
            imageZoompan: "zoompan=z=1.06:x='(iw-iw/zoom)*(0.5+0.15*sin(on*0.7))':y='(ih-ih/zoom)*(0.5+0.15*cos(on*0.9))':d=1:s=${evenW}x$evenH:fps=$fps",
            videoScaleCrop: "scale=trunc(iw*1.06/2)*2:trunc(ih*1.06/2)*2,crop=$evenW:$evenH:x='(iw-$evenW)*(0.5+0.35*sin(t*20))':y='(ih-$evenH)*(0.5+0.35*cos(t*24))'",
          );
          break;
        case 'wobble':
          filters.add("rotate='0.05*sin(8*PI*t/$durStr)':ow=$evenW:oh=$evenH:c=$rotColor");
          break;
        case 'rocking':
          filters.add("rotate='0.08*sin(2*PI*t/2)':ow=$evenW:oh=$evenH:c=$rotColor");
          break;
        case 'rotateClockwise':
          filters.add("rotate='2*PI*t/$durStr':ow=$evenW:oh=$evenH:c=$rotColor");
          break;
        case 'rotateCounterClockwise':
          filters.add("rotate='-2*PI*t/$durStr':ow=$evenW:oh=$evenH:c=$rotColor");
          break;
        case 'rotateIn':
          if (anim.isEntrance) filters.add('fade=t=in:st=0:d=$aSecStr');
          filters.add("rotate='-(1.0-min(1,t/$aSecStr))*0.5':ow=$evenW:oh=$evenH:c=$rotColor");
          if (anim.isExit) filters.add('fade=t=out:st=$stOutStr:d=$aSecStr');
          break;
        case 'continuousRotation':
          filters.add("rotate='2*PI*t/3':ow=$evenW:oh=$evenH:c=$rotColor");
          break;
        case 'fadePulse':
        case 'flickerOpacity':
          filters.add('fade=t=in:st=0:d=0.250');
          break;
      }
    }

    if (isScaledDownVideo) {
      final offX = (t.positionX * evenW * 0.5).round();
      final offY = (t.positionY * evenH * 0.5).round();
      final xExpr = offX != 0 ? 'max(0,min(ow-iw,(ow-iw)/2+$offX))' : '(ow-iw)/2';
      final yExpr = offY != 0 ? 'max(0,min(oh-ih,(oh-ih)/2+$offY))' : '(oh-ih)/2';
      filters.add('pad=$evenW:$evenH:$xExpr:$yExpr:color=$rotColor');
      if (t.rotation != 0) {
        filters.add('rotate=${t.rotation}:ow=$evenW:oh=$evenH:c=$rotColor');
      }
    }

    return filters.join(',');
  }
}
