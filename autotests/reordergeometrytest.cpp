// SPDX-License-Identifier: LGPL-2.0-or-later

#include <QFile>
#include <QJSEngine>
#include <QQmlComponent>
#include <QQmlEngine>
#include <QTest>

class ReorderGeometryTest : public QObject
{
    Q_OBJECT

private Q_SLOTS:
    void qmlLoads();
    void targetIndex_data();
    void targetIndex();
};

void ReorderGeometryTest::qmlLoads()
{
    QQmlEngine engine;
    QQmlComponent component(&engine, QUrl::fromLocalFile(QFINDTESTDATA("../src/qml/main.qml")), QQmlComponent::PreferSynchronous);
    QVERIFY2(component.isReady(), qPrintable(component.errorString()));
}

void ReorderGeometryTest::targetIndex_data()
{
    QTest::addColumn<bool>("vertical");
    QTest::addColumn<bool>("rtl");
    QTest::addColumn<bool>("bottomToTop");
    QTest::addColumn<int>("lanes");
    QTest::addColumn<int>("count");
    QTest::addColumn<QPoint>("position");
    QTest::addColumn<int>("current");
    QTest::addColumn<int>("expected");

    QTest::newRow("horizontal-start") << false << false << false << 1 << 5 << QPoint(-20, -10) << 2 << 0;
    QTest::newRow("horizontal-end") << false << false << false << 1 << 5 << QPoint(170, 30) << 2 << 4;
    QTest::newRow("horizontal-multi-row-start") << false << false << false << 2 << 6 << QPoint(-1, 35) << 3 << 0;
    QTest::newRow("horizontal-multi-row-end") << false << false << false << 2 << 6 << QPoint(61, 5) << 2 << 5;
    QTest::newRow("horizontal-rtl-start") << false << true << false << 2 << 6 << QPoint(61, 35) << 3 << 0;
    QTest::newRow("horizontal-rtl-end") << false << true << false << 2 << 6 << QPoint(-1, 5) << 2 << 5;
    QTest::newRow("horizontal-incomplete-end") << false << false << false << 2 << 5 << QPoint(80, 35) << 2 << 4;
    QTest::newRow("vertical-start") << true << false << false << 2 << 6 << QPoint(35, -1) << 3 << 0;
    QTest::newRow("vertical-end") << true << false << false << 2 << 6 << QPoint(5, 61) << 2 << 5;
    QTest::newRow("vertical-reversed-start") << true << true << true << 2 << 6 << QPoint(5, 61) << 3 << 0;
    QTest::newRow("vertical-reversed-end") << true << true << true << 2 << 6 << QPoint(35, -1) << 2 << 5;
    QTest::newRow("vertical-incomplete-end") << true << false << false << 2 << 5 << QPoint(35, 80) << 2 << 4;
    QTest::newRow("cross-axis-projection") << false << false << false << 1 << 5 << QPoint(50, -25) << 0 << 2;
    QTest::newRow("inside-hysteresis") << false << false << false << 1 << 5 << QPoint(21, 10) << 0 << 0;
    QTest::newRow("inside-next-cell") << false << false << false << 1 << 5 << QPoint(25, 10) << 0 << 1;
    QTest::newRow("single-icon") << false << false << false << 1 << 1 << QPoint(50, 50) << 0 << 0;
}

void ReorderGeometryTest::targetIndex()
{
    QFETCH(bool, vertical);
    QFETCH(bool, rtl);
    QFETCH(bool, bottomToTop);
    QFETCH(int, lanes);
    QFETCH(int, count);
    QFETCH(QPoint, position);
    QFETCH(int, current);
    QFETCH(int, expected);

    QFile script(QFINDTESTDATA("../src/qml/ReorderGeometry.js"));
    QVERIFY(script.open(QIODevice::ReadOnly));
    QJSEngine engine;
    const auto loaded = engine.evaluate(QString::fromUtf8(script.readAll()), script.fileName());
    QVERIFY2(!loaded.isError(), qPrintable(loaded.toString()));

    const int majorCount = (count + lanes - 1) / lanes;
    QJSValue grid = engine.newObject();
    grid.setProperty(QStringLiteral("rowsOrColumns"), lanes);
    grid.setProperty(QStringLiteral("cellWidth"), 20);
    grid.setProperty(QStringLiteral("cellHeight"), 20);
    grid.setProperty(QStringLiteral("width"), 20 * (vertical ? lanes : majorCount));
    grid.setProperty(QStringLiteral("height"), 20 * (vertical ? majorCount : lanes));

    const auto result = engine.globalObject().property(QStringLiteral("targetIndex")).call({position.x(), position.y(), current, count, grid, vertical, rtl, bottomToTop});
    QVERIFY2(!result.isError(), qPrintable(result.toString()));
    QCOMPARE(result.toInt(), expected);
}

QTEST_MAIN(ReorderGeometryTest)

#include "reordergeometrytest.moc"
