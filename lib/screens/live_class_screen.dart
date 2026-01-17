import 'dart:async';
import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import '../models/user_model.dart';
import '../models/class_model.dart';
import '../services/firebase_service.dart';
import 'attendance_report_screen.dart';

class LiveClassScreen extends StatefulWidget {
  final ClassModel classModel;
  final UserModel user;
  final bool isTeacher;

  const LiveClassScreen({
    super.key,
    required this.classModel,
    required this.user,
    required this.isTeacher,
  });

  @override
  State<LiveClassScreen> createState() => _LiveClassScreenState();
}

class _LiveClassScreenState extends State<LiveClassScreen> {
  RtcEngine? _engine;
  final List<int> _remoteUsers = [];
  bool _isMuted = false;
  bool _isCameraOff = false;
  bool _isInitialized = false;
  bool _isScreenSharing = false;
  bool _isFrontCamera = true;
  bool _showParticipants = false;
  bool _isJoinedChannel = false;
  String? _errorMessage;

  // Attendance tracking
  String? _sessionId;
  final List<ParticipantInfo> _participants = [];
  StreamSubscription? _attendanceSubscription;

  static const String appId = "b453f30a0e1d4c6c8ae70d946c07a340";
  static const String token = "007eJxTYMixWXzgcqVZ0rZXvucYNXjErs6/4nlLy/70duO/FW+OtL9QYEgyMTVOMzZINEg1TDFJNku2SEw1N0ixNDFLNjBPNDYxcCvNzmwIZGT48WkaIyMDBIL4nAweqTk5+fFJRfkMDABsgyNa";
  static const String channelName = "Hello_bro";

  @override
  void initState() {
    super.initState();
    _initializeAgora();
    // Add timeout for connection
    Future.delayed(const Duration(seconds: 15), () {
      if (mounted && !_isJoinedChannel && _errorMessage == null) {
        setState(() {
          _errorMessage = 'Connection timeout. Please check your internet connection and try again.';
        });
      }
    });
  }

  Future<void> _initializeAgora() async {
    // Request all permissions
    Map<Permission, PermissionStatus> statuses = await [
      Permission.microphone,
      Permission.camera,
    ].request();

    bool allGranted = statuses.values.every(
      (status) => status == PermissionStatus.granted,
    );

    if (!allGranted) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Camera and Microphone permissions are required. Please enable them in settings.'),
            backgroundColor: Colors.red,
            duration: Duration(seconds: 3),
          ),
        );
      }
      // Try to open app settings
      await openAppSettings();
      return;
    }

    try {
      _engine = createAgoraRtcEngine();
      await _engine!.initialize(
        const RtcEngineContext(
          appId: appId,
          channelProfile: ChannelProfileType.channelProfileCommunication,
        ),
      );

      // Set up event handlers BEFORE joining
      _engine!.registerEventHandler(
        RtcEngineEventHandler(
          onJoinChannelSuccess: (RtcConnection connection, int elapsed) {
            debugPrint("Local user ${connection.localUid} joined channel");
            if (mounted) {
              setState(() {
                _isJoinedChannel = true;
                _isInitialized = true;
              });
              _onLocalUserJoined();
            }
          },
          onUserJoined: (RtcConnection connection, int remoteUid, int elapsed) {
            debugPrint("Remote user $remoteUid joined");
            if (mounted) {
              setState(() {
                if (!_remoteUsers.contains(remoteUid)) {
                  _remoteUsers.add(remoteUid);
                }
              });
              _onRemoteUserJoined(remoteUid);
            }
          },
          onUserOffline: (RtcConnection connection, int remoteUid, UserOfflineReasonType reason) {
            debugPrint("Remote user $remoteUid left: $reason");
            if (mounted) {
              setState(() => _remoteUsers.remove(remoteUid));
              _onRemoteUserLeft(remoteUid);
            }
          },
          onError: (ErrorCodeType err, String msg) {
            debugPrint("Agora Error: $err - $msg");
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Error: $msg'),
                  backgroundColor: Colors.red,
                ),
              );
            }
          },
          onLocalVideoStateChanged: (VideoSourceType source, LocalVideoStreamState state, LocalVideoStreamReason reason) {
            debugPrint("Local video state: $state, reason: $reason");
          },
          onLocalAudioStateChanged: (RtcConnection connection, LocalAudioStreamState state, LocalAudioStreamReason reason) {
            debugPrint("Local audio state: $state, reason: $reason");
          },
          onConnectionStateChanged: (RtcConnection connection, ConnectionStateType state, ConnectionChangedReasonType reason) {
            debugPrint("Connection state: $state, reason: $reason");
            if (state == ConnectionStateType.connectionStateFailed) {
              if (mounted) {
                setState(() {
                  _errorMessage = 'Connection failed: $reason';
                });
              }
            }
          },
          onTokenPrivilegeWillExpire: (RtcConnection connection, String token) {
            debugPrint("Token will expire soon");
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Session token expiring soon. Please rejoin if disconnected.'),
                  backgroundColor: Colors.orange,
                ),
              );
            }
          },
        ),
      );

      // Enable video and audio modules FIRST
      await _engine!.enableVideo();
      await _engine!.enableAudio();

      // Set default video source to camera
      await _engine!.enableLocalVideo(true);
      await _engine!.enableLocalAudio(true);

      // Set audio profile for better quality
      await _engine!.setAudioProfile(
        profile: AudioProfileType.audioProfileDefault,
        scenario: AudioScenarioType.audioScenarioChatroom,
      );

      // Set video configuration
      await _engine!.setVideoEncoderConfiguration(
        const VideoEncoderConfiguration(
          dimensions: VideoDimensions(width: 640, height: 480),
          frameRate: 15,
          bitrate: 800,
          orientationMode: OrientationMode.orientationModeAdaptive,
        ),
      );

      // Set client role - everyone is broadcaster in this app
      await _engine!.setClientRole(role: ClientRoleType.clientRoleBroadcaster);

      // Start camera preview with front camera
      await _engine!.startPreview(sourceType: VideoSourceType.videoSourceCamera);

      // Small delay to allow camera to initialize
      await Future.delayed(const Duration(milliseconds: 500));

      // Join the channel FIRST - don't block on attendance
      await _joinChannel();

      // Start attendance session if teacher, or get existing session if student
      // Do this AFTER joining channel so it doesn't block the video
      try {
        if (widget.isTeacher) {
          _sessionId = await FirebaseService.startAttendanceSession(
            classId: widget.classModel.id,
            className: widget.classModel.name,
            teacherId: widget.user.id,
          );
        } else {
          // Student: get the latest active session for this class
          _sessionId = await FirebaseService.getActiveSessionId(widget.classModel.id);
        }
        debugPrint("Session ID: $_sessionId");
      } catch (e) {
        debugPrint("Error with attendance session: $e");
        // Don't fail the whole initialization for attendance issues
      }
    } catch (e) {
      debugPrint("Error initializing Agora: $e");
      if (mounted) {
        setState(() {
          _errorMessage = e.toString();
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error initializing video call: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _joinChannel() async {
    try {
      await _engine!.joinChannel(
        token: token,
        channelId: channelName,
        options: const ChannelMediaOptions(
          autoSubscribeVideo: true,
          autoSubscribeAudio: true,
          publishCameraTrack: true,
          publishMicrophoneTrack: true,
          clientRoleType: ClientRoleType.clientRoleBroadcaster,
        ),
        uid: 0,
      );
      debugPrint("Joining channel: $channelName");
    } catch (e) {
      debugPrint("Error joining channel: $e");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to join channel: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  void _onLocalUserJoined() {
    _participants.add(ParticipantInfo(
      odiduid: 0,
      name: widget.user.fullName,
      odiduserId: widget.user.id,
      joinTime: DateTime.now(),
      isTeacher: widget.isTeacher,
    ));

    if (!widget.isTeacher && _sessionId != null) {
      FirebaseService.recordStudentJoin(
        sessionId: _sessionId!,
        odiduserId: widget.user.id,
        studentName: widget.user.fullName,
        classId: widget.classModel.id,
      );
    }
  }

  void _onRemoteUserJoined(int remoteUid) {
    final participant = ParticipantInfo(
      odiduid: remoteUid,
      name: 'User $remoteUid',
      odiduserId: remoteUid.toString(),
      joinTime: DateTime.now(),
      isTeacher: false,
    );

    setState(() {
      _participants.add(participant);
    });

    _showNotification('${participant.name} joined the class', Colors.green);
  }

  void _onRemoteUserLeft(int remoteUid) {
    final participant = _participants.firstWhere(
      (p) => p.odiduid == remoteUid,
      orElse: () => ParticipantInfo(
        odiduid: remoteUid,
        name: 'User $remoteUid',
        odiduserId: remoteUid.toString(),
        joinTime: DateTime.now(),
        isTeacher: false,
      ),
    );

    setState(() {
      _participants.removeWhere((p) => p.odiduid == remoteUid);
    });

    _showNotification('${participant.name} left the class', Colors.orange);

    if (widget.isTeacher && _sessionId != null) {
      FirebaseService.recordStudentLeave(
        sessionId: _sessionId!,
        odiduserId: participant.odiduserId,
      );
    }
  }

  void _showNotification(String message, Color color) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(
              color == Colors.green ? Icons.person_add : Icons.person_remove,
              color: Colors.white,
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(message)),
          ],
        ),
        backgroundColor: color,
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.only(bottom: 100, left: 16, right: 16),
      ),
    );
  }

  Future<void> _toggleMute() async {
    try {
      final newMuteState = !_isMuted;
      await _engine?.muteLocalAudioStream(newMuteState);
      setState(() => _isMuted = newMuteState);
      debugPrint("Microphone ${newMuteState ? 'muted' : 'unmuted'}");
    } catch (e) {
      debugPrint("Error toggling mute: $e");
    }
  }

  Future<void> _toggleCamera() async {
    try {
      final newCameraState = !_isCameraOff;
      if (newCameraState) {
        // Turn off camera
        await _engine?.enableLocalVideo(false);
        await _engine?.muteLocalVideoStream(true);
        await _engine?.stopPreview(sourceType: VideoSourceType.videoSourceCamera);
      } else {
        // Turn on camera
        await _engine?.enableLocalVideo(true);
        await _engine?.startPreview(sourceType: VideoSourceType.videoSourceCamera);
        await _engine?.muteLocalVideoStream(false);
      }
      setState(() => _isCameraOff = newCameraState);
      debugPrint("Camera ${newCameraState ? 'off' : 'on'}");
    } catch (e) {
      debugPrint("Error toggling camera: $e");
    }
  }

  Future<void> _switchCamera() async {
    try {
      await _engine?.switchCamera();
      setState(() => _isFrontCamera = !_isFrontCamera);
      debugPrint("Switched to ${_isFrontCamera ? 'front' : 'back'} camera");
    } catch (e) {
      debugPrint("Error switching camera: $e");
    }
  }

  Future<void> _toggleScreenShare() async {
    if (!widget.isTeacher) return;

    try {
      if (_isScreenSharing) {
        // Stop screen sharing
        await _engine?.stopScreenCapture();

        // Update channel to publish camera again
        await _engine?.updateChannelMediaOptions(
          const ChannelMediaOptions(
            publishScreenTrack: false,
            publishCameraTrack: true,
            publishMicrophoneTrack: true,
          ),
        );

        await _engine?.startPreview();
        setState(() => _isScreenSharing = false);

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Screen sharing stopped'),
              backgroundColor: Colors.orange,
              duration: Duration(seconds: 2),
            ),
          );
        }
      } else {
        // Start screen sharing
        await _engine?.stopPreview();

        // Start screen capture
        await _engine?.startScreenCapture(
          const ScreenCaptureParameters2(
            captureVideo: true,
            captureAudio: true,
            videoParams: ScreenVideoParameters(
              dimensions: VideoDimensions(width: 1280, height: 720),
              frameRate: 15,
              bitrate: 1500,
            ),
          ),
        );

        // Update channel to publish screen track
        await _engine?.updateChannelMediaOptions(
          const ChannelMediaOptions(
            publishScreenTrack: true,
            publishCameraTrack: false,
            publishMicrophoneTrack: true,
          ),
        );

        setState(() => _isScreenSharing = true);

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Screen sharing started - Students can now see your screen'),
              backgroundColor: Colors.green,
              duration: Duration(seconds: 2),
            ),
          );
        }
      }
    } catch (e) {
      debugPrint("Screen share error: $e");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Screen sharing error: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _leaveChannel() async {
    try {
      if (_isScreenSharing) {
        await _engine?.stopScreenCapture();
      }

      if (widget.isTeacher && _sessionId != null) {
        await FirebaseService.endAttendanceSession(_sessionId!);
        await FirebaseService.updateClassLiveStatus(widget.classModel.id, false);
      }

      await _engine?.leaveChannel();
    } catch (e) {
      debugPrint("Error leaving channel: $e");
    }

    if (!mounted) return;
    Navigator.pop(context);
  }

  void _showParticipantsList() {
    setState(() => _showParticipants = !_showParticipants);
  }

  void _openAttendanceReport() {
    if (_sessionId == null) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AttendanceReportScreen(
          sessionId: _sessionId!,
          classModel: widget.classModel,
        ),
      ),
    );
  }

  @override
  void dispose() {
    _attendanceSubscription?.cancel();
    _engine?.leaveChannel();
    _engine?.release();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            _buildVideoGrid(),
            _buildTopBar(),
            if (_showParticipants) _buildParticipantsPanel(),
            _buildBottomControls(),
          ],
        ),
      ),
    );
  }

  Widget _buildTopBar() {
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.black.withValues(alpha: 0.8),
              Colors.transparent,
            ],
          ),
        ),
        child: Row(
          children: [
            IconButton(
              icon: const Icon(Icons.arrow_back, color: Colors.white),
              onPressed: _leaveChannel,
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.classModel.name,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    widget.classModel.subject,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.8),
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            ),
            GestureDetector(
              onTap: _showParticipantsList,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.blue,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.people, color: Colors.white, size: 18),
                    const SizedBox(width: 6),
                    Text(
                      '${_participants.length}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: _isScreenSharing ? Colors.green : Colors.red,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    _isScreenSharing ? 'SHARING' : 'LIVE',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildParticipantsPanel() {
    return Positioned(
      top: 80,
      right: 16,
      child: Container(
        width: 250,
        constraints: const BoxConstraints(maxHeight: 400),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.95),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white24),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Participants (${_participants.length})',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  if (widget.isTeacher)
                    IconButton(
                      icon: const Icon(Icons.assessment, color: Colors.blue, size: 20),
                      onPressed: _openAttendanceReport,
                      tooltip: 'View Attendance Report',
                    ),
                ],
              ),
            ),
            const Divider(color: Colors.white24, height: 1),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: _participants.length,
                itemBuilder: (context, index) {
                  final participant = _participants[index];
                  return ListTile(
                    leading: CircleAvatar(
                      backgroundColor: participant.isTeacher ? Colors.blue : Colors.green,
                      radius: 16,
                      child: Text(
                        participant.name.isNotEmpty ? participant.name[0].toUpperCase() : '?',
                        style: const TextStyle(color: Colors.white, fontSize: 14),
                      ),
                    ),
                    title: Text(
                      participant.name,
                      style: const TextStyle(color: Colors.white, fontSize: 14),
                    ),
                    subtitle: Text(
                      participant.isTeacher ? 'Teacher' : 'Student',
                      style: TextStyle(color: Colors.grey[400], fontSize: 12),
                    ),
                    trailing: Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: Colors.green,
                        shape: BoxShape.circle,
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBottomControls() {
    return Positioned(
      bottom: 0,
      left: 0,
      right: 0,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.bottomCenter,
            end: Alignment.topCenter,
            colors: [
              Colors.black.withValues(alpha: 0.9),
              Colors.transparent,
            ],
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _buildControlButton(
              icon: _isMuted ? Icons.mic_off : Icons.mic,
              label: _isMuted ? 'Unmute' : 'Mute',
              isActive: !_isMuted,
              activeColor: Colors.white,
              inactiveColor: Colors.red,
              onPressed: _toggleMute,
            ),
            _buildControlButton(
              icon: _isCameraOff ? Icons.videocam_off : Icons.videocam,
              label: _isCameraOff ? 'Start' : 'Stop',
              isActive: !_isCameraOff,
              activeColor: Colors.white,
              inactiveColor: Colors.red,
              onPressed: _toggleCamera,
            ),
            _buildControlButton(
              icon: Icons.cameraswitch,
              label: 'Flip',
              isActive: true,
              activeColor: Colors.white,
              onPressed: _switchCamera,
            ),
            if (widget.isTeacher)
              _buildControlButton(
                icon: _isScreenSharing ? Icons.stop_screen_share : Icons.screen_share,
                label: _isScreenSharing ? 'Stop' : 'Share',
                isActive: true,
                activeColor: _isScreenSharing ? Colors.green : Colors.white,
                onPressed: _toggleScreenShare,
              ),
            _buildControlButton(
              icon: Icons.call_end,
              label: 'Leave',
              isActive: false,
              activeColor: Colors.red,
              inactiveColor: Colors.red,
              isEndCall: true,
              onPressed: _leaveChannel,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildVideoGrid() {
    if (_errorMessage != null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, color: Colors.red, size: 60),
            const SizedBox(height: 16),
            const Text(
              'Connection Error',
              style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Text(
                _errorMessage!,
                style: TextStyle(color: Colors.grey[400], fontSize: 14),
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: () {
                setState(() => _errorMessage = null);
                _initializeAgora();
              },
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.blue,
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      );
    }

    if (!_isInitialized && !_isJoinedChannel) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const CircularProgressIndicator(color: Colors.white),
            const SizedBox(height: 16),
            const Text(
              'Connecting...',
              style: TextStyle(color: Colors.white, fontSize: 16),
            ),
            const SizedBox(height: 8),
            Text(
              'Channel: $channelName',
              style: TextStyle(color: Colors.grey[400], fontSize: 12),
            ),
          ],
        ),
      );
    }

    final totalUsers = _remoteUsers.length + 1;

    if (totalUsers == 1) {
      return Stack(
        children: [
          Positioned.fill(
            child: !_isCameraOff && !_isScreenSharing && _engine != null
                ? AgoraVideoView(
                    controller: VideoViewController(
                      rtcEngine: _engine!,
                      canvas: const VideoCanvas(uid: 0),
                    ),
                  )
                : _buildNoVideoPlaceholder(
                    widget.user.fullName,
                    _isScreenSharing ? 'Screen Sharing Active' : 'Camera Off',
                  ),
          ),
        ],
      );
    }

    if (totalUsers == 2) {
      return Column(
        children: [
          Expanded(
            flex: 3,
            child: AgoraVideoView(
              controller: VideoViewController.remote(
                rtcEngine: _engine!,
                canvas: VideoCanvas(uid: _remoteUsers.first),
                connection: RtcConnection(channelId: channelName),
              ),
            ),
          ),
          Expanded(
            flex: 1,
            child: Container(
              margin: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white24, width: 2),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: !_isCameraOff && !_isScreenSharing && _engine != null
                    ? AgoraVideoView(
                        controller: VideoViewController(
                          rtcEngine: _engine!,
                          canvas: const VideoCanvas(uid: 0),
                        ),
                      )
                    : _buildNoVideoPlaceholder(widget.user.fullName, 'You'),
              ),
            ),
          ),
        ],
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.all(8),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: totalUsers <= 4 ? 2 : 3,
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
      ),
      itemCount: totalUsers,
      itemBuilder: (context, index) {
        if (index == 0) {
          return ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: !_isCameraOff && !_isScreenSharing && _engine != null
                ? AgoraVideoView(
                    controller: VideoViewController(
                      rtcEngine: _engine!,
                      canvas: const VideoCanvas(uid: 0),
                    ),
                  )
                : _buildNoVideoPlaceholder(widget.user.fullName, 'You'),
          );
        }
        final remoteUid = _remoteUsers[index - 1];
        return ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: AgoraVideoView(
            controller: VideoViewController.remote(
              rtcEngine: _engine!,
              canvas: VideoCanvas(uid: remoteUid),
              connection: RtcConnection(channelId: channelName),
            ),
          ),
        );
      },
    );
  }

  Widget _buildNoVideoPlaceholder(String name, String subtitle) {
    return Container(
      color: Colors.grey[900],
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircleAvatar(
              radius: 40,
              backgroundColor: const Color(0xFF1565C0),
              child: Text(
                name.isNotEmpty ? name[0].toUpperCase() : '?',
                style: const TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              name,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: TextStyle(
                color: Colors.grey[400],
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildControlButton({
    required IconData icon,
    required String label,
    required bool isActive,
    required VoidCallback onPressed,
    Color activeColor = Colors.white,
    Color inactiveColor = Colors.grey,
    bool isEndCall = false,
  }) {
    final Color bgColor = isEndCall
        ? Colors.red
        : isActive
            ? activeColor
            : inactiveColor;

    final Color iconColor = isEndCall || !isActive || activeColor != Colors.white
        ? Colors.white
        : Colors.black;

    return GestureDetector(
      onTap: onPressed,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              color: bgColor,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: bgColor.withValues(alpha: 0.3),
                  blurRadius: 8,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Icon(icon, color: iconColor, size: 24),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }
}

class ParticipantInfo {
  final int odiduid;
  final String name;
  final String odiduserId;
  final DateTime joinTime;
  final bool isTeacher;
  DateTime? leaveTime;

  ParticipantInfo({
    required this.odiduid,
    required this.name,
    required this.odiduserId,
    required this.joinTime,
    this.isTeacher = false,
    this.leaveTime,
  });
}
