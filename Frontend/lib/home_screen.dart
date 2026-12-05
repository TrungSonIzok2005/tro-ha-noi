import 'dart:async';
import 'package:flutter/material.dart';
import 'api.dart';
import 'models.dart';
import 'room_widgets.dart';
import 'room_detail.dart';
import 'profile_screen.dart';
import 'ui_helpers.dart';
import 'design.dart';
import 'tenant_invoices.dart';
import 'landlord_buildings.dart';
import 'tenant_building_discovery.dart';
import 'tenant_assistant.dart';
import 'community_screens.dart';

class HomeScreen extends StatefulWidget {
  final Session session;
  const HomeScreen({super.key, required this.session});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Session get s => widget.session;
  List<Room> rooms = [];
  Map<String, String> searchIndex = {};
  List<Json> bookings = [], reports = [], users = [], reviews = [];
  Set<String> saved = {}, features = {};
  Json stats = {};
  bool loading = true, busy = false, hasLoaded = false;
  Future<void>? reloadPending;
  Timer? searchDebounce;
  Timer? notificationTimer;
  bool checkingNotifications = false;
  int unreadNotifications = 0;
  final invoicesKey = GlobalKey<TenantInvoicesScreenState>();
  final buildingsKey = GlobalKey<LandlordBuildingsScreenState>();
  bool roomDataDirty = false;
  String? error, district;
  String query = '', sort = 'default', statusFilter = 'all';
  String? selectedTenantBuilding;
  String roomQuery = '';
  final buildingSearch = TextEditingController(),
      buildingRoomSearch = TextEditingController();
  Object? buildingResultKey, roomResultKey;
  List<BuildingListing> cachedBuildings = [];
  List<Room> cachedRooms = [];
  bool get isTenantDiscovery => s.role == 'tenant' && index == 0;
  int index = 0, maxPrice = 100000000, minArea = 0;
  List<String> get pages => s.role == 'admin'
      ? ['Tin đăng', 'Tài khoản', 'Đánh giá', 'Báo cáo', 'Cá nhân']
      : s.role == 'landlord'
      ? ['Phòng của tôi', 'Tòa nhà', 'Lịch hẹn', 'Cá nhân']
      : ['Tìm tòa nhà', 'Đã lưu', 'Lịch hẹn', 'Hóa đơn', 'Cá nhân'];
  String get page => pages[index];
  @override
  void initState() {
    super.initState();
    reload();
    checkNotifications();
    notificationTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => checkNotifications(),
    );
  }

  @override
  void dispose() {
    searchDebounce?.cancel();
    notificationTimer?.cancel();
    buildingSearch.dispose();
    buildingRoomSearch.dispose();
    super.dispose();
  }

  void searchChanged(String value) {
    searchDebounce?.cancel();
    searchDebounce = Timer(const Duration(milliseconds: 80), () {
      if (mounted) setState(() => query = value);
    });
  }

  Future<void> checkNotifications() async {
    if (checkingNotifications ||
        !mounted ||
        s.user == null ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return;
    }
    checkingNotifications = true;
    try {
      final data = await s.api.call('GET', '/notifications');
      if (mounted) {
        setState(
          () => unreadNotifications = (data['unread_count'] as num).toInt(),
        );
      }
    } catch (_) {
      /* Keep the current badge through a transient network failure. */
    } finally {
      checkingNotifications = false;
    }
  }

  Future<void> openInbox() async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => CommunityInboxScreen(session: s)),
    );
    if (mounted) checkNotifications();
  }

  Future<void> reload() =>
      reloadPending ??= loadData().whenComplete(() => reloadPending = null);

  Future<void> loadData() async {
    if (mounted) {
      setState(() {
        loading = true;
        error = null;
      });
    }
    try {
      final results = await Future.wait<dynamic>([
        s.api.list(
          '/rooms${s.role == 'admin'
              ? '?scope=all'
              : s.role == 'landlord'
              ? '?scope=mine'
              : ''}',
        ),
        s.api.list('/bookings'),
        s.api.list('/reports'),
        if (s.role == 'tenant') s.api.call('GET', '/favorites'),
        if (s.role == 'admin') ...[
          s.api.list('/admin/users'),
          s.api.list('/reviews'),
          s.api.call('GET', '/admin/stats'),
        ],
      ]);
      if (!mounted) return;
      setState(() {
        hasLoaded = true;
        rooms = (results[0] as List<Json>).map(Room.fromJson).toList();
        searchIndex = {
          for (final room in rooms)
            room.id: normalize(
              '${room.title} ${room.address} ${room.district} ${room.buildingName} ${room.roomNumber} tầng ${room.floor ?? ''}',
            ),
        };
        bookings = results[1] as List<Json>;
        reports = results[2] as List<Json>;
        if (s.role == 'tenant') saved = Set<String>.from(results[3] as List);
        if (s.role == 'admin') {
          users = results[3] as List<Json>;
          reviews = results[4] as List<Json>;
          stats = Map<String, dynamic>.from(results[5] as Map);
        }
      });
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> act(Future<void> Function() action) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await action();
      buildingsKey.currentState?.invalidate();
      await reload();
    } catch (e) {
      if (mounted) message(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> edit([Room? room]) async {
    if (busy) return;
    List<Json> buildings;
    setState(() => busy = true);
    try {
      buildings = await s.api.list('/landlord/buildings');
    } catch (e) {
      if (mounted) message(context, e);
      return;
    } finally {
      if (mounted) setState(() => busy = false);
    }
    if (!mounted) return;
    final result = await Navigator.push<Room>(
      context,
      MaterialPageRoute(
        builder: (_) => RoomEditor(room: room, buildings: buildings),
      ),
    );
    if (result == null || !mounted) return;
    await act(() async {
      await s.api.call(
        room == null ? 'POST' : 'PUT',
        room == null ? '/rooms' : '/rooms/${room.id}',
        result.toJson(),
      );
      if (mounted) message(context, 'Đã gửi tin chờ quản trị viên duyệt.');
    });
  }

  Future<void> moderate(Room room, String status) async {
    String reason = '';
    if (status != 'approved') {
      final input = await askText(
        context,
        'Lý do ${stateName(status).toLowerCase()}',
        maximum: 500,
      );
      if (input == null) return;
      reason = input;
    }
    await act(() async {
      await s.api.call('PUT', '/admin/rooms/${room.id}', {
        'status': status,
        'reason': reason,
      });
    });
  }

  Future<void> toggleFavorite(Room room) async {
    if (busy) return;
    final existed = saved.contains(room.id);
    setState(() {
      busy = true;
      existed ? saved.remove(room.id) : saved.add(room.id);
    });
    try {
      await s.api.call('PUT', '/favorites/${room.id}', {'saved': !existed});
    } catch (e) {
      if (mounted) {
        setState(() => existed ? saved.add(room.id) : saved.remove(room.id));
        message(context, e);
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> openRoom(Room room) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => RoomDetail(
          session: s,
          room: room,
          onChanged: () => roomDataDirty = true,
        ),
      ),
    );
    if (mounted && s.user != null && roomDataDirty) {
      roomDataDirty = false;
      await reload();
    }
  }

  Future<void> filters() async {
    double price = maxPrice.toDouble(), area = minArea.toDouble();
    final chosen = {...features};
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (c) => StatefulBuilder(
        builder: (c, update) => SafeArea(
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Bộ lọc phòng',
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    price == 100000000
                        ? 'Giá: tất cả'
                        : 'Giá tối đa: ${(price / 1000000).toStringAsFixed(1)} triệu/tháng',
                  ),
                  Slider(
                    value: price == 100000000 ? 10500000 : price,
                    min: 500000,
                    max: 10500000,
                    divisions: 20,
                    onChanged: (v) =>
                        update(() => price = v == 10500000 ? 100000000 : v),
                  ),
                  Text('Diện tích tối thiểu: ${area.round()} m²'),
                  Slider(
                    value: area,
                    min: 0,
                    max: 100,
                    divisions: 20,
                    onChanged: (v) => update(() => area = v),
                  ),
                  Wrap(
                    spacing: 8,
                    children: amenities
                        .map(
                          (f) => FilterChip(
                            label: Text(f),
                            selected: chosen.contains(f),
                            onSelected: (v) => update(() {
                              v ? chosen.add(f) : chosen.remove(f);
                            }),
                          ),
                        )
                        .toList(),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      TextButton(
                        onPressed: () => update(() {
                          price = 100000000;
                          area = 0;
                          chosen.clear();
                        }),
                        child: const Text('Đặt lại'),
                      ),
                      const Spacer(),
                      FilledButton(
                        onPressed: () {
                          setState(() {
                            maxPrice = price.round();
                            minArea = area.round();
                            features = chosen;
                          });
                          Navigator.pop(c);
                        },
                        child: const Text('Áp dụng'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Room> visibleRooms() {
    final key = (
      rooms,
      s.role,
      page,
      query,
      statusFilter,
      district,
      maxPrice,
      minArea,
      features.join('\u0000'),
      saved.join('\u0000'),
      selectedTenantBuilding,
      roomQuery,
      sort,
    );
    if (key == roomResultKey) return cachedRooms;
    final needle = normalize(query.trim());
    var visible = s.role == 'tenant'
        ? (page == 'Đã lưu'
              ? rooms.where((r) => saved.contains(r.id)).toList()
              : searchRooms(
                      rooms
                          .where(
                            (r) =>
                                r.status == 'approved' &&
                                (district == null ||
                                    (r.buildingDistrict.isNotEmpty
                                            ? r.buildingDistrict
                                            : r.district) ==
                                        district),
                          )
                          .toList(),
                      maxPrice: maxPrice,
                      minArea: minArea,
                      features: features,
                    )
                    .where(
                      (r) =>
                          selectedTenantBuilding == null ||
                          (discoveryBuildingKey(r) == selectedTenantBuilding &&
                              (searchIndex[r.id] ?? '').contains(
                                normalize(roomQuery.trim()),
                              )),
                    )
                    .toList())
        : rooms
              .where(
                (r) =>
                    (statusFilter == 'all' || r.status == statusFilter) &&
                    (searchIndex[r.id] ?? '').contains(needle),
              )
              .toList();
    if (sort == 'price') visible.sort((a, b) => a.price.compareTo(b.price));
    if (sort == 'area') visible.sort((a, b) => b.area.compareTo(a.area));
    if (sort == 'rating') visible.sort((a, b) => b.rating.compareTo(a.rating));
    roomResultKey = key;
    return cachedRooms = visible;
  }

  List<BuildingListing> buildingResults() {
    final key = (
      rooms,
      query,
      district,
      maxPrice,
      minArea,
      features.join('\u0000'),
      sort,
    );
    if (key == buildingResultKey) return cachedBuildings;
    final result = discoverBuildings(
      rooms,
      query: query,
      district: district,
      maxPrice: maxPrice,
      minArea: minArea,
      features: features,
    );
    if (sort == 'price') {
      result.sort((a, b) => a.minPrice.compareTo(b.minPrice));
    }
    if (sort == 'area') result.sort((a, b) => b.maxArea.compareTo(a.maxArea));
    if (sort == 'rating') result.sort((a, b) => b.rating.compareTo(a.rating));
    buildingResultKey = key;
    return cachedBuildings = result;
  }

  void openBuilding(BuildingListing building) {
    searchDebounce?.cancel();
    setState(() {
      selectedTenantBuilding = building.key;
      roomQuery = '';
      buildingRoomSearch.clear();
    });
  }

  void leaveBuilding() {
    searchDebounce?.cancel();
    setState(() {
      selectedTenantBuilding = null;
      roomQuery = '';
      buildingRoomSearch.clear();
    });
  }

  Widget discoveryHeader(List<BuildingListing> buildings, int count) {
    final chosen = buildings
        .where((b) => b.key == selectedTenantBuilding)
        .firstOrNull;
    final inside = selectedTenantBuilding != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (inside) ...[
          TextButton.icon(
            onPressed: leaveBuilding,
            icon: const Icon(Icons.arrow_back),
            label: const Text('Tất cả tòa nhà'),
          ),
          Text(
            chosen?.name ?? 'Phòng trong tòa nhà',
            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
          ),
          if (chosen != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text(chosen.address),
            ),
        ] else
          const WorkspaceIntro(
            title: 'Tìm tòa nhà, chọn phòng ưng ý',
            subtitle:
                'Chọn tòa nhà hoặc nhà trọ phù hợp, rồi khám phá các phòng còn trống bên trong.',
            icon: Icons.apartment_rounded,
          ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextField(
                key: ValueKey(
                  inside ? 'building-room-search' : 'building-search',
                ),
                controller: inside ? buildingRoomSearch : buildingSearch,
                autocorrect: false,
                hintLocales: vietnameseInputLocales,
                decoration: InputDecoration(
                  hintText: inside
                      ? 'Số phòng, tên phòng, tầng…'
                      : 'Tên tòa nhà, khu vực, địa chỉ…',
                  prefixIcon: const Icon(Icons.search),
                ),
                onChanged: inside
                    ? (v) {
                        searchDebounce?.cancel();
                        searchDebounce = Timer(
                          const Duration(milliseconds: 80),
                          () {
                            if (mounted) setState(() => roomQuery = v);
                          },
                        );
                      }
                    : searchChanged,
              ),
            ),
            const SizedBox(width: 10),
            IconButton.filled(
              onPressed: filters,
              tooltip: 'Bộ lọc',
              padding: const EdgeInsets.all(16),
              icon: Badge(
                isLabelVisible:
                    maxPrice != 100000000 ||
                    minArea != 0 ||
                    features.isNotEmpty,
                child: const Icon(Icons.tune),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              ChoiceChip(
                label: const Text('Tất cả khu vực'),
                selected: district == null,
                onSelected: (_) => setState(() => district = null),
              ),
              ...districts.map(
                (d) => Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: ChoiceChip(
                    label: Text(d),
                    selected: district == d,
                    onSelected: (_) => setState(() => district = d),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: Text(
                inside
                    ? '$count phòng trống'
                    : '${buildings.length} tòa nhà / nhà trọ',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            DropdownButton<String>(
              value: sort,
              underline: const SizedBox.shrink(),
              items: const [
                DropdownMenuItem(value: 'default', child: Text('Mới nhất')),
                DropdownMenuItem(value: 'price', child: Text('Giá thấp nhất')),
                DropdownMenuItem(value: 'area', child: Text('Rộng nhất')),
                DropdownMenuItem(value: 'rating', child: Text('Đánh giá cao')),
              ],
              onChanged: (v) => setState(() => sort = v!),
            ),
          ],
        ),
        if (inside && count == 0)
          empty(
            'Không có phòng trống phù hợp trong tòa. Hãy thay đổi bộ lọc hoặc chọn tòa khác.',
          ),
        if (!inside && buildings.isEmpty)
          empty(
            'Chưa có tòa nhà hoặc nhà trọ có phòng trống phù hợp. Hãy thử khu vực hoặc bộ lọc khác.',
          ),
      ],
    );
  }

  Widget roomList([List<Room>? result]) {
    final visible = result ?? visibleRooms();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (page != 'Đã lưu') ...[
          if (s.role == 'tenant') ...[
            const DiscoverBanner(),
            const SizedBox(height: 18),
          ],
          Row(
            children: [
              Expanded(
                child: TextField(
                  onChanged: searchChanged,
                  autocorrect: false,
                  hintLocales: vietnameseInputLocales,
                  decoration: const InputDecoration(
                    hintText: 'Tìm tên phòng, địa chỉ…',
                    prefixIcon: Icon(Icons.search),
                  ),
                ),
              ),
              if (s.role == 'tenant')
                Padding(
                  padding: const EdgeInsets.only(left: 10),
                  child: IconButton.filled(
                    onPressed: filters,
                    tooltip: 'Bộ lọc',
                    padding: const EdgeInsets.all(16),
                    icon: Badge(
                      isLabelVisible:
                          maxPrice != 100000000 ||
                          minArea != 0 ||
                          features.isNotEmpty,
                      child: const Icon(Icons.tune),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (s.role == 'tenant')
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  ChoiceChip(
                    label: const Text('Tất cả khu vực'),
                    selected: district == null,
                    onSelected: (_) => setState(() => district = null),
                  ),
                  ...districts.map(
                    (d) => Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: ChoiceChip(
                        label: Text(d),
                        selected: district == d,
                        onSelected: (_) => setState(() => district = d),
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: ['all', 'pending', 'approved', 'rejected', 'hidden']
                    .map(
                      (v) => Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(v == 'all' ? 'Tất cả' : stateName(v)),
                          selected: statusFilter == v,
                          onSelected: (_) => setState(() => statusFilter = v),
                        ),
                      ),
                    )
                    .toList(),
              ),
            ),
        ],
        Row(
          children: [
            Expanded(
              child: Text(
                '${visible.length} phòng',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 18,
                ),
              ),
            ),
            DropdownButton<String>(
              underline: const SizedBox.shrink(),
              style: const TextStyle(
                color: Color(0xFF60736B),
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
              value: sort,
              items: const [
                DropdownMenuItem(value: 'default', child: Text('Mới nhất')),
                DropdownMenuItem(value: 'price', child: Text('Giá thấp nhất')),
                DropdownMenuItem(value: 'area', child: Text('Rộng nhất')),
                DropdownMenuItem(value: 'rating', child: Text('Đánh giá cao')),
              ],
              onChanged: (v) => setState(() => sort = v!),
            ),
          ],
        ),
        if (visible.isEmpty)
          empty(
            s.role == 'landlord'
                ? 'Bạn chưa có tin phù hợp. Nhấn Đăng phòng để tạo tin mới.'
                : 'Chưa có phòng phù hợp. Tin cần được quản trị viên duyệt để xuất hiện ở đây.',
          ),
      ],
    );
  }

  Widget roomTile(Room room) => Column(
    key: ValueKey(room.id),
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (s.role != 'tenant')
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(
            '${stateName(room.status)}${room.reason.isEmpty ? '' : ' • ${room.reason}'}',
            style: const TextStyle(color: green, fontWeight: FontWeight.w600),
          ),
        ),
      RoomCard(
        room: room,
        saved: saved.contains(room.id),
        onSave: s.role == 'tenant' ? () => toggleFavorite(room) : null,
        onOpen: () => openRoom(room),
        onEdit: s.role == 'landlord' ? () => edit(room) : null,
        onDelete: s.role == 'landlord'
            ? () async {
                if (await confirm(
                  context,
                  'Xóa tin đăng?',
                  'Tin, lịch hẹn và đánh giá liên quan sẽ bị xóa.',
                )) {
                  await act(() async {
                    await s.api.call('DELETE', '/rooms/${room.id}');
                  });
                }
              }
            : null,
      ),
      if (s.role == 'admin')
        Padding(
          padding: const EdgeInsets.only(bottom: 22),
          child: Wrap(
            spacing: 8,
            children: [
              if (room.status != 'approved')
                FilledButton(
                  onPressed: () => moderate(room, 'approved'),
                  child: const Text('Duyệt'),
                ),
              if (room.status == 'pending')
                OutlinedButton(
                  onPressed: () => moderate(room, 'rejected'),
                  child: const Text('Từ chối'),
                ),
              if (room.status != 'hidden')
                OutlinedButton(
                  onPressed: () => moderate(room, 'hidden'),
                  child: const Text('Ẩn tin'),
                ),
            ],
          ),
        ),
    ],
  );

  bool get isRoomPage =>
      ['Tìm tòa nhà', 'Đã lưu', 'Phòng của tôi', 'Tin đăng'].contains(page);

  Widget roomScroll() {
    final listBuildings = isTenantDiscovery && selectedTenantBuilding == null;
    final visible = listBuildings ? <Room>[] : visibleRooms();
    final buildings = isTenantDiscovery
        ? buildingResults()
        : <BuildingListing>[];
    return CustomScrollView(
      key: PageStorageKey(
        isTenantDiscovery ? '$page:${selectedTenantBuilding ?? 'all'}' : page,
      ),
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (s.role != 'tenant')
                  WorkspaceIntro(
                    title: s.role == 'admin'
                        ? 'Góc quản trị'
                        : 'Không gian của bạn',
                    subtitle: s.role == 'admin'
                        ? 'Theo dõi và kiểm duyệt tin đăng.'
                        : 'Quản lý tin đăng, đón người thuê phù hợp.',
                    icon: Icons.home_work_outlined,
                  ),
                if (page == 'Đã lưu')
                  const WorkspaceIntro(
                    title: 'Những nơi bạn thích',
                    subtitle: 'Lưu lại hôm nay, chọn một nơi để gọi là nhà.',
                    icon: Icons.favorite_border_rounded,
                  ),
                if (loading || busy) const LinearProgressIndicator(),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                if (s.role == 'admin')
                  Wrap(
                    spacing: 8,
                    children: [
                      Chip(label: Text('${stats['users'] ?? 0} tài khoản')),
                      Chip(label: Text('${stats['rooms'] ?? 0} tin')),
                      Chip(label: Text('${stats['pending'] ?? 0} chờ duyệt')),
                      Chip(label: Text('${stats['reports'] ?? 0} báo cáo mở')),
                    ],
                  ),
                if (isTenantDiscovery)
                  discoveryHeader(buildings, visible.length)
                else
                  roomList(visible),
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 100),
          sliver: SliverList.builder(
            itemCount: listBuildings ? buildings.length : visible.length,
            itemBuilder: (_, index) => listBuildings
                ? BuildingDiscoveryCard(
                    building: buildings[index],
                    onOpen: () => openBuilding(buildings[index]),
                  )
                : roomTile(visible[index]),
          ),
        ),
      ],
    );
  }

  Widget bookingList([List<Json>? records]) => Column(
    children: [
      if ((records ?? bookings).isEmpty) empty('Chưa có lịch hẹn xem phòng.'),
      for (final b in records ?? bookings)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  b['title'] as String,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                  ),
                ),
                Text(localDate(b['scheduled'] as String)),
                Text(
                  stateName(b['status'] as String),
                  style: const TextStyle(color: green),
                ),
                if (s.role == 'landlord')
                  SelectableText('${b['name']} • ${b['phone']}'),
                if ((b['message'] as String).isNotEmpty)
                  Text(b['message'] as String),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    if (s.role == 'landlord' && b['status'] == 'pending') ...[
                      bookingButton(b, 'confirmed', 'Xác nhận'),
                      bookingButton(b, 'rejected', 'Từ chối'),
                    ],
                    if (s.role == 'landlord' && b['status'] == 'confirmed')
                      bookingButton(b, 'completed', 'Đã xem phòng'),
                    if ((s.role == 'tenant' &&
                            ['pending', 'confirmed'].contains(b['status'])) ||
                        (s.role == 'landlord' && b['status'] == 'confirmed'))
                      bookingButton(b, 'cancelled', 'Hủy lịch'),
                  ],
                ),
              ],
            ),
          ),
        ),
    ],
  );
  Widget bookingButton(Json b, String state, String label) => OutlinedButton(
    onPressed: () async {
      if (await confirm(
        context,
        '$label?',
        'Cập nhật lịch hẹn của phòng ${b['title']}.',
      )) {
        await act(() async {
          await s.api.call('PUT', '/bookings/${b['id']}', {'status': state});
        });
      }
    },
    child: Text(label),
  );
  Widget userList([List<Json>? records]) => Column(
    children: [
      for (final u in records ?? users)
        Card(
          child: ListTile(
            isThreeLine: true,
            title: Text('${u['name']}${u['blocked'] == 1 ? ' • Đã khóa' : ''}'),
            subtitle: Text('${u['email']}\n${roleName(u['role'] as String)}'),
            trailing: u['role'] == 'admin'
                ? const Icon(Icons.admin_panel_settings)
                : IconButton(
                    tooltip: u['blocked'] == 1 ? 'Mở khóa' : 'Khóa tài khoản',
                    icon: Icon(
                      u['blocked'] == 1 ? Icons.lock_open : Icons.block,
                    ),
                    onPressed: () async {
                      if (await confirm(
                        context,
                        u['blocked'] == 1
                            ? 'Mở khóa tài khoản?'
                            : 'Khóa tài khoản?',
                        'Áp dụng cho ${u['email']}. Khi khóa, các phiên đăng nhập sẽ bị thu hồi và tin của người này bị ẩn khỏi tìm kiếm.',
                      )) {
                        await act(() async {
                          await s.api.call('PUT', '/admin/users/${u['id']}', {
                            'blocked': u['blocked'] != 1,
                          });
                        });
                      }
                    },
                  ),
          ),
        ),
    ],
  );
  Widget reviewList([List<Json>? records]) => Column(
    children: [
      if ((records ?? reviews).isEmpty) empty('Chưa có đánh giá.'),
      for (final r in records ?? reviews)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${r['title']} • ${r['stars']} ★',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                Text('${r['name']} • ${localDate(r['created'] as String)}'),
                Text(r['comment'] as String),
                if ((r['reply'] as String).isNotEmpty)
                  Text('Chủ trọ: ${r['reply']}'),
                TextButton(
                  onPressed: () => act(() async {
                    await s.api.call('PUT', '/admin/reviews/${r['id']}', {
                      'hidden': r['hidden'] != 1,
                    });
                  }),
                  child: Text(
                    r['hidden'] == 1 ? 'Hiện lại đánh giá' : 'Ẩn đánh giá',
                  ),
                ),
              ],
            ),
          ),
        ),
    ],
  );
  Widget reportList([List<Json>? records]) => Column(
    children: [
      if ((records ?? reports).isEmpty) empty('Chưa có báo cáo.'),
      for (final r in records ?? reports)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  r['title'] as String,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                Text(r['reason'] as String),
                Text(
                  stateName(r['status'] as String),
                  style: const TextStyle(color: green),
                ),
                if ((r['resolution'] as String).isNotEmpty)
                  Text('Kết quả: ${r['resolution']}'),
                if (s.role == 'admin' && r['status'] == 'open')
                  Wrap(
                    spacing: 8,
                    children: [
                      TextButton(
                        onPressed: () async {
                          final result = await askText(
                            context,
                            'Kết quả xử lý báo cáo',
                          );
                          if (result != null) {
                            await act(() async {
                              await s.api.call(
                                'PUT',
                                '/admin/reports/${r['id']}',
                                {'resolution': result},
                              );
                            });
                          }
                        },
                        child: const Text('Ghi nhận xử lý'),
                      ),
                      TextButton(
                        onPressed: () async {
                          final reason = await askText(
                            context,
                            'Lý do ẩn tin',
                            maximum: 500,
                          );
                          if (reason != null) {
                            await act(() async {
                              await s.api.call(
                                'PUT',
                                '/admin/rooms/${r['room_id']}',
                                {'status': 'hidden', 'reason': reason},
                              );
                            });
                          }
                        },
                        child: const Text('Ẩn tin bị báo cáo'),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
    ],
  );
  @override
  Widget build(BuildContext context) {
    final profile = page == 'Cá nhân';
    final isInvoices = page == 'Hóa đơn';
    final isBuildings = page == 'Tòa nhà';
    final activityRecords = switch (page) {
      'Lịch hẹn' => bookings,
      'Tài khoản' => users,
      'Đánh giá' => reviews,
      'Báo cáo' => reports,
      _ => <Json>[],
    };
    Widget activityTile(List<Json> records) => switch (page) {
      'Lịch hẹn' => bookingList(records),
      'Tài khoản' => userList(records),
      'Đánh giá' => reviewList(records),
      'Báo cáo' => reportList(records),
      _ => const SizedBox.shrink(),
    };
    final normalContent = profile
        ? ProfileScreen(session: s, reports: reports, onChanged: () => reload())
        : loading && !hasLoaded
        ? const Center(child: CircularProgressIndicator())
        : error != null && !hasLoaded
        ? Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(error!, textAlign: TextAlign.center),
                  FilledButton(onPressed: reload, child: const Text('Thử lại')),
                ],
              ),
            ),
          )
        : RefreshIndicator(
            onRefresh: reload,
            child: AbsorbPointer(
              absorbing: busy,
              child: isRoomPage
                  ? roomScroll()
                  : ListView.builder(
                      key: PageStorageKey(page),
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
                      physics: const AlwaysScrollableScrollPhysics(),
                      itemCount: activityRecords.length + 1,
                      itemBuilder: (context, position) {
                        if (position > 0) {
                          return activityTile([activityRecords[position - 1]]);
                        }
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            WorkspaceIntro(
                              title: page == 'Lịch hẹn'
                                  ? 'Hẹn gặp không gian mới'
                                  : page,
                              subtitle: switch (page) {
                                'Lịch hẹn' =>
                                  'Theo dõi lịch xem phòng và các xác nhận tại đây.',
                                'Tài khoản' =>
                                  'Theo dõi tài khoản và trạng thái truy cập.',
                                'Đánh giá' =>
                                  'Lắng nghe trải nghiệm, giữ cộng đồng đáng tin cậy.',
                                _ =>
                                  'Theo dõi nội dung và kết quả xử lý trong một nơi.',
                              },
                              icon: switch (page) {
                                'Lịch hẹn' => Icons.event_available_outlined,
                                'Tài khoản' => Icons.people_outline,
                                'Đánh giá' => Icons.star_outline,
                                _ => Icons.flag_outlined,
                              },
                            ),
                            if (busy || loading)
                              const LinearProgressIndicator(),
                            if (error != null && hasLoaded)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 12,
                                ),
                                child: Text(
                                  error!,
                                  style: TextStyle(
                                    color: Theme.of(context).colorScheme.error,
                                  ),
                                ),
                              ),
                            if (activityRecords.isEmpty) activityTile([]),
                          ],
                        );
                      },
                    ),
            ),
          );
    return PopScope(
      canPop: !isTenantDiscovery || selectedTenantBuilding == null,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && isTenantDiscovery && selectedTenantBuilding != null) {
          leaveBuilding();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: isTenantDiscovery && selectedTenantBuilding == null
              ? const FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: BrandMark(),
                )
              : Text(isTenantDiscovery ? 'Phòng trong tòa' : page),
          actions: [
            IconButton(
              tooltip: 'Thông báo & cộng đồng',
              onPressed: busy ? null : openInbox,
              icon: Badge(
                isLabelVisible: unreadNotifications > 0,
                label: Text(
                  unreadNotifications > 99 ? '99+' : '$unreadNotifications',
                ),
                child: const Icon(Icons.notifications_outlined),
              ),
            ),
            IconButton(
              onPressed: loading || busy
                  ? null
                  : (isInvoices
                        ? () => invoicesKey.currentState?.reload()
                        : isBuildings
                        ? () => buildingsKey.currentState?.reload()
                        : reload),
              tooltip: 'Tải lại dữ liệu',
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: s.role == 'tenant'
                  ? IndexedStack(
                      index: isInvoices ? 1 : 0,
                      children: [
                        normalContent,
                        TenantInvoicesScreen(
                          key: invoicesKey,
                          session: s,
                          active: isInvoices,
                        ),
                      ],
                    )
                  : s.role == 'landlord'
                  ? IndexedStack(
                      index: isBuildings ? 1 : 0,
                      children: [
                        normalContent,
                        LandlordBuildingsScreen(
                          key: buildingsKey,
                          session: s,
                          active: isBuildings,
                          onChanged: () => roomDataDirty = true,
                        ),
                      ],
                    )
                  : normalContent,
            ),
          ),
        ),
        floatingActionButton: Padding(
          padding: EdgeInsets.only(
            right: ((MediaQuery.sizeOf(context).width - 800) / 2).clamp(
              0,
              double.infinity,
            ),
          ),
          child: s.role == 'landlord' && index == 0
              ? FloatingActionButton.extended(
                  onPressed: busy ? null : () => edit(),
                  icon: const Icon(Icons.add),
                  label: const Text('Đăng phòng'),
                )
              : s.role == 'tenant' && index == 0
              ? FloatingActionButton.extended(
                  onPressed: () => Navigator.push<void>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => TenantAssistantScreen(
                        session: s,
                        onChanged: () => reload(),
                      ),
                    ),
                  ),
                  icon: const Icon(Icons.chat_bubble_outline),
                  label: const Text('Tư vấn trọ'),
                )
              : const SizedBox.shrink(),
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: index,
          onDestinationSelected: busy
              ? null
              : (v) {
                  setState(() => index = v);
                  if (v == 0 && roomDataDirty) {
                    roomDataDirty = false;
                    reload();
                  }
                },
          destinations: pages
              .map(
                (p) => NavigationDestination(
                  icon: Icon(switch (p) {
                    'Tìm tòa nhà' => Icons.search,
                    'Đã lưu' => Icons.favorite_border,
                    'Lịch hẹn' => Icons.calendar_month_outlined,
                    'Hóa đơn' => Icons.receipt_long_outlined,
                    'Tòa nhà' => Icons.apartment_rounded,
                    'Cá nhân' => Icons.person_outline,
                    'Tài khoản' => Icons.people_outline,
                    'Đánh giá' => Icons.star_outline,
                    'Báo cáo' => Icons.flag_outlined,
                    _ => Icons.home_work_outlined,
                  }),
                  label: p,
                ),
              )
              .toList(),
        ),
      ),
    );
  }
}
