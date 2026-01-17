import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  RtcEngine? _engine;
  bool _localUserJoined = false;
  int? _remoteUid;
  String token = "007eJxTYMixWXzgcqVZ0rZXvucYNXjErs6/4nlLy/70duO/FW+OtL9QYEgyMTVOMzZINEg1TDFJNku2SEw1N0ixNDFLNjBPNDYxcCvNzmwIZGT48WkaIyMDBIL4nAweqTk5+fFJRfkMDABsgyNa";
  String channelName = "Hello_bro";
  bool _isMuted = false;
  bool _isCameraOff = false;

  // Set up the Agora RTC engine instance
  Future<void> _initializeAgoraVoiceSDK() async {
    _engine = createAgoraRtcEngine();
    await _engine!.initialize(
      const RtcEngineContext(
        appId: "b453f30a0e1d4c6c8ae70d946c07a340",
        channelProfile: ChannelProfileType.channelProfileCommunication,
      ),
    );

    // Enable video module
    await _engine!.enableVideo();
    await _engine!.startPreview();

    _setupEventHandlers();
  }

  // Register an event handler for Agora RTC
  void _setupEventHandlers() {
    _engine?.registerEventHandler(
      RtcEngineEventHandler(
        onJoinChannelSuccess: (RtcConnection connection, int elapsed) {
          debugPrint("Local user ${connection.localUid} joined");
          setState(() => _localUserJoined = true);
        },
        onUserJoined: (RtcConnection connection, int remoteUid, int elapsed) {
          debugPrint("Remote user $remoteUid joined");
          setState(() => _remoteUid = remoteUid);
        },
        onUserOffline:
            (
              RtcConnection connection,
              int remoteUid,
              UserOfflineReasonType reason,
            ) {
              debugPrint("Remote user $remoteUid left");
              setState(() => _remoteUid = null);
            },
      ),
    );
  }

  // Join a channel
  Future<void> _joinChannel() async {
    try {
      await _engine!.joinChannel(
        token: token,
        channelId: channelName,
        options: const ChannelMediaOptions(
          autoSubscribeVideo:
              true, // Automatically subscribe to all video streams
          autoSubscribeAudio:
              true, // Automatically subscribe to all audio streams
          publishCameraTrack: true, // Publish camera-captured video
          publishMicrophoneTrack: true, // Publish microphone-captured audio
          // Use clientRoleBroadcaster to act as a host or clientRoleAudience for audience
          clientRoleType: ClientRoleType.clientRoleBroadcaster,
        ),
        uid: 0,
      );
      debugPrint("Successfully joined channel");
    } catch (e) {
      debugPrint("Error joining channel: $e");
      if (e.toString().contains('-17')) {
        // Already in channel, update UI state
        setState(() => _localUserJoined = true);
      }
    }
  }

  Future<void> _requestPermissions() async {
    await [Permission.microphone, Permission.camera].request();
  }

  // Toggle microphone mute/unmute
  void _toggleMute() async {
    setState(() {
      _isMuted = !_isMuted;
    });
    await _engine?.muteLocalAudioStream(_isMuted);
  }

  // Toggle camera on/off
  void _toggleCamera() async {
    setState(() {
      _isCameraOff = !_isCameraOff;
    });
    if (_isCameraOff) {
      // Stop camera
      await _engine?.stopPreview();
      await _engine?.muteLocalVideoStream(true);
    } else {
      // Start camera
      await _engine?.startPreview();
      await _engine?.muteLocalVideoStream(false);
    }
  }

  @override
  void initState() {
    super.initState();
    _initializeApp();
  }

  Future<void> _initializeApp() async {
    await _requestPermissions();
    await _initializeAgoraVoiceSDK();
  }

  @override
  void dispose() {
    _engine?.leaveChannel();
    _engine?.release();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[900],
      appBar: AppBar(
        centerTitle: true,
        backgroundColor: Colors.black,
        elevation: 0,
        title: const Text(
          'Video Call',
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
      ),
      body: Stack(
        children: [
          // Remote user video (main view)
          Container(
            width: double.infinity,
            height: double.infinity,
            color: Colors.black,
            child: _remoteUid != null
                ? AgoraVideoView(
                    controller: VideoViewController.remote(
                      rtcEngine: _engine!,
                      canvas: VideoCanvas(uid: _remoteUid),
                      connection: RtcConnection(channelId: channelName),
                    ),
                  )
                : Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.person_off,
                          size: 80,
                          color: Colors.grey[700],
                        ),
                        const SizedBox(height: 16),
                        Text(
                          "Waiting for others to join...",
                          style: TextStyle(
                            color: Colors.grey[400],
                            fontSize: 18,
                          ),
                        ),
                      ],
                    ),
                  ),
          ),

          // Local user video (picture-in-picture)
          Positioned(
            top: 20,
            right: 20,
            child: Container(
              width: 120,
              height: 160,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white, width: 2),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.5),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: _localUserJoined && !_isCameraOff
                    ? AgoraVideoView(
                        controller: VideoViewController(
                          rtcEngine: _engine!,
                          canvas: const VideoCanvas(uid: 0),
                        ),
                      )
                    : Container(
                        color: Colors.grey[800],
                        child: Center(
                          child: Icon(
                            Icons.videocam_off,
                            color: Colors.grey[600],
                            size: 40,
                          ),
                        ),
                      ),
              ),
            ),
          ),

          // Channel info badge
          Positioned(
            top: 20,
            left: 20,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.blue, width: 1),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    _localUserJoined ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                    color: _localUserJoined ? Colors.green : Colors.grey,
                    size: 16,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    channelName,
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

          // Bottom control buttons
          Positioned(
            bottom: 40,
            left: 0,
            right: 0,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Control buttons when in call
                if (_localUserJoined)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 40),
                    margin: const EdgeInsets.only(bottom: 20),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        // Mute/Unmute button
                        FloatingActionButton(
                          onPressed: _toggleMute,
                          backgroundColor: _isMuted ? Colors.red : Colors.white,
                          child: Icon(
                            _isMuted ? Icons.mic_off : Icons.mic,
                            color: _isMuted ? Colors.white : Colors.black,
                            size: 28,
                          ),
                        ),
                        // Camera On/Off button
                        FloatingActionButton(
                          onPressed: _toggleCamera,
                          backgroundColor: _isCameraOff ? Colors.red : Colors.white,
                          child: Icon(
                            _isCameraOff ? Icons.videocam_off : Icons.videocam,
                            color: _isCameraOff ? Colors.white : Colors.black,
                            size: 28,
                          ),
                        ),
                      ],
                    ),
                  ),
                // Join/Leave button
                Center(
                  child: _localUserJoined
                      ? Container(
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          child: ElevatedButton.icon(
                            onPressed: () async {
                              await _engine?.leaveChannel();
                              setState(() {
                                _localUserJoined = false;
                                _remoteUid = null;
                                _isMuted = false;
                                _isCameraOff = false;
                              });
                            },
                            icon: const Icon(Icons.call_end, size: 28),
                            label: const Text(
                              'Leave Call',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.red,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 32,
                                vertical: 16,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(30),
                              ),
                              elevation: 8,
                            ),
                          ),
                        )
                      : Container(
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          child: ElevatedButton.icon(
                            onPressed: _joinChannel,
                            icon: const Icon(Icons.video_call, size: 28),
                            label: const Text(
                              'Join Call',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.green,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 32,
                                vertical: 16,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(30),
                              ),
                              elevation: 8,
                            ),
                          ),
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
