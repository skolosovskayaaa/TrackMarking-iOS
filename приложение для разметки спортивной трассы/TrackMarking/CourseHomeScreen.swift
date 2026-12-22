import SwiftUI
import TrackMarkingCore

/// Главная страница с созданием трассы и списком ранее записанных обходов.
struct CourseHomeScreen: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let courses: [SavedCourseSummary]
    let loading: Bool
    let loadFailed: Bool
    let onRetry: () -> Void
    let onCreate: () -> Void

    private var gridColumns: [GridItem] {
        let count = dynamicTypeSize.isAccessibilitySize ? 1 : 2
        return Array(repeating: GridItem(.flexible(), spacing: 12), count: count)
    }

    var body: some View {
        let palette = CoursePalette(colorScheme)

        CourseScreenLayout {
            brandHeader(palette)

            CourseHeroCard()

            Button(action: onCreate) {
                Label("Создать трассу", systemImage: "plus")
            }
            .buttonStyle(CourseActionStyle(kind: .primary))

            VStack(alignment: .leading, spacing: 10) {
                sectionHeading("Возможности", subtitle: "Всё для спокойного и точного обхода")

                LazyVGrid(columns: gridColumns, spacing: 12) {
                    CourseFeatureTile(
                        icon: "location.north.line.fill", title: "GPS-маршрут",
                        detail: "Запись пути на карте"
                    )
                    CourseFeatureTile(
                        icon: "mappin.and.ellipse", title: "Препятствия",
                        detail: "Метки и фотографии"
                    )
                    CourseFeatureTile(
                        icon: "point.3.connected.trianglepath.dotted", title: "Контрольные точки",
                        detail: "Расчёт по минутам"
                    )
                    CourseFeatureTile(
                        icon: "speaker.wave.2.fill", title: "Звуковые сигналы",
                        detail: "Оповещения в пути"
                    )
                }
            }

            CourseWalkCard()

            LazyVStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Мои трассы")
                        .font(CourseTypography.section)
                        .foregroundStyle(palette.ink)
                        .accessibilityAddTraits(.isHeader)

                    Spacer(minLength: 8)

                    if !courses.isEmpty {
                        Text(courses.count.formatted())
                            .font(.subheadline.weight(.semibold).monospacedDigit())
                            .foregroundStyle(palette.action)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(palette.accentSurface, in: Capsule())
                    }
                }

                if loading {
                    CoursePanel {
                        ProgressView("Загружаем трассы…")
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                } else if loadFailed {
                    CoursePanel {
                        VStack(alignment: .leading, spacing: 10) {
                            Label("Не удалось прочитать сохранённые трассы.", systemImage: "exclamationmark.triangle")
                                .font(.subheadline)
                                .foregroundStyle(palette.error)
                            Button("Повторить", action: onRetry)
                                .buttonStyle(CourseActionStyle(kind: .secondary))
                        }
                    }
                } else if courses.isEmpty {
                    emptyState(palette)
                } else {
                    ForEach(courses) { course in
                        NavigationLink(value: CourseDestination.saved(course.id)) {
                            savedCourseRow(course, palette: palette)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func brandHeader(_ palette: CoursePalette) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "figure.equestrian.sports")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(palette.actionInk)
                .frame(width: 46, height: 46)
                .background(palette.action, in: RoundedRectangle(cornerRadius: 15))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text("Приложение для разметки спортивной трассы")
                    .fixedSize(horizontal: false, vertical: true)
                    .font(.title2.weight(.bold))
                    .foregroundStyle(palette.ink)
                Text("ПОДГОТОВКА К КРОССУ")
                    .font(.caption2.weight(.semibold))
                    .tracking(1.1)
                    .foregroundStyle(palette.mutedInk)
            }

            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    private func sectionHeading(_ title: LocalizedStringKey, subtitle: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(CourseTypography.section)
                .accessibilityAddTraits(.isHeader)
            Text(subtitle)
                .font(.subheadline)
                .foregroundStyle(CoursePalette(colorScheme).mutedInk)
        }
    }

    private func emptyState(_ palette: CoursePalette) -> some View {
        CoursePanel {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "point.topleft.down.to.point.bottomright.curvepath")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(palette.action)
                    .frame(width: 42, height: 42)
                    .background(palette.accentSurface, in: RoundedRectangle(cornerRadius: 13))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Трасс пока нет")
                        .font(CourseTypography.cardTitle)
                    Text("Создайте первую трассу — после записи она появится здесь.")
                        .font(.subheadline)
                        .foregroundStyle(palette.mutedInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    // Строка строится по кратким сведениям и открывает полную запись по UUID.
    private func savedCourseRow(_ course: SavedCourseSummary, palette: CoursePalette) -> some View {
        CoursePanel {
            HStack(spacing: 12) {
                Image(systemName: "map.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.action)
                    .frame(width: 40, height: 40)
                    .background(palette.accentSurface, in: RoundedRectangle(cornerRadius: 12))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 4) {
                    Text(course.name)
                        .font(CourseTypography.cardTitle)
                        .foregroundStyle(palette.ink)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(course.finishedAt.formatted(
                        .dateTime.day().month().year().locale(Locale(identifier: "ru_RU"))
                    ))
                    .font(.caption)
                    .foregroundStyle(palette.mutedInk)
                }

                Spacer(minLength: 4)

                VStack(alignment: .trailing, spacing: 5) {
                    Text(formattedDistance(course.distanceMeters))
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .foregroundStyle(palette.ink)
                    Image(systemName: "arrow.up.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.action)
                }
            }
        }
    }
}

private struct CourseHeroCard: View {
    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .bottomLeading) {
                Image("CourseHero")
                    .resizable()
                    .scaledToFill()
                    .frame(width: geometry.size.width, height: geometry.size.height)
                    .clipped()

                LinearGradient(
                    stops: [
                        .init(color: .black.opacity(0.02), location: 0),
                        .init(color: .black.opacity(0.18), location: 0.42),
                        .init(color: .black.opacity(0.76), location: 1),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )

                VStack(alignment: .leading, spacing: 8) {
                    Text("ИЗУЧИ ТРАССУ")
                        .font(.caption2.weight(.bold))
                        .tracking(1.2)
                        .foregroundStyle(.white.opacity(0.9))

                    Text("Изучи трассу.\nЗапомни каждый метр.")
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .fixedSize(horizontal: false, vertical: true)

                    Text("Запиши маршрут, отметь препятствия и рассчитай контрольные точки.")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.92))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(.white)
                .padding(18)
            }
            .accessibilityElement(children: .combine)
        }
        .frame(height: 286)
        .clipShape(RoundedRectangle(cornerRadius: 22))
        .overlay {
            RoundedRectangle(cornerRadius: 22)
                .strokeBorder(.white.opacity(0.45), lineWidth: 1)
                .allowsHitTesting(false)
        }
    }
}

private struct CourseFeatureTile: View {
    @Environment(\.colorScheme) private var colorScheme
    let icon: String
    let title: String
    let detail: String

    var body: some View {
        let palette = CoursePalette(colorScheme)

        CoursePanel {
            VStack(alignment: .leading, spacing: 9) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(palette.action)
                    .frame(width: 34, height: 34)
                    .background(palette.accentSurface, in: RoundedRectangle(cornerRadius: 11))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(palette.mutedInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

private struct CourseWalkCard: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = CoursePalette(colorScheme)

        CoursePanel {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Обходи до старта")
                        .font(CourseTypography.cardTitle)
                    Text("Пройди маршрут пешком, запомни связки и отметь важные точки.")
                        .font(.subheadline)
                        .foregroundStyle(palette.mutedInk)
                        .fixedSize(horizontal: false, vertical: true)
                }

                HStack(spacing: 10) {
                    CoursePhotoTile(image: "CourseWalk", title: "Пеший обход")
                    CoursePhotoTile(image: "CourseRoute", title: "План маршрута")
                }
            }
        }
    }
}

private struct CoursePhotoTile: View {
    let image: String
    let title: LocalizedStringKey

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .bottomLeading) {
                Image(image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: geometry.size.width, height: geometry.size.height)
                    .clipped()
                LinearGradient(
                    colors: [.clear, .black.opacity(0.62)],
                    startPoint: .center,
                    endPoint: .bottom
                )
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(9)
            }
            .clipShape(RoundedRectangle(cornerRadius: 13))
            .accessibilityElement(children: .combine)
        }
        .frame(height: 116)
    }
}
