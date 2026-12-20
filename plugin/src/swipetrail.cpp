// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later

#include "swipetrail.h"

#include <QSGGeometryNode>
#include <QSGVertexColorMaterial>

#include <algorithm>
#include <cmath>

namespace {

qreal distance(const QPointF &a, const QPointF &b)
{
    return std::hypot(b.x() - a.x(), b.y() - a.y());
}

} // namespace

SwipeTrail::SwipeTrail(QQuickItem *parent)
    : QQuickItem(parent)
{
    setFlag(ItemHasContents, true);
    connect(this, &SwipeTrail::changed, this, &QQuickItem::update);
}

void SwipeTrail::add(qreal x, qreal y)
{
    const QPointF p(x, y);
    if (!m_points.isEmpty() && distance(m_points.last(), p) < 1)
        return;
    m_points.append(p);
    // What is past the tail goes.
    qreal length = 0;
    for (int i = m_points.size() - 1; i > 0; --i) {
        length += distance(m_points.at(i), m_points.at(i - 1));
        if (length > m_length) {
            m_points.remove(0, i - 1);
            break;
        }
    }
    update();
}

void SwipeTrail::clear()
{
    m_points.clear();
    update();
}

QSGNode *SwipeTrail::updatePaintNode(QSGNode *old, UpdatePaintNodeData *)
{
    auto *node = static_cast<QSGGeometryNode *>(old);
    if (!node) {
        node = new QSGGeometryNode;
        auto *geometry = new QSGGeometry(QSGGeometry::defaultAttributes_ColoredPoint2D(), 0);
        geometry->setDrawingMode(GL_TRIANGLE_STRIP);
        node->setGeometry(geometry);
        node->setFlag(QSGNode::OwnsGeometry);
        node->setMaterial(new QSGVertexColorMaterial);
        node->setFlag(QSGNode::OwnsMaterial);
    }
    const int n = m_points.size() > 1 ? m_points.size() : 0;
    QSGGeometry *geometry = node->geometry();
    geometry->allocate(2 * n);
    QSGGeometry::ColoredPoint2D *v = geometry->vertexDataAsColoredPoint2D();
    qreal fromHead = 0;
    for (int i = n - 1; i >= 0; --i) {
        if (i < n - 1)
            fromHead += distance(m_points.at(i), m_points.at(i + 1));
        const float share = float(std::max<qreal>(0, 1 - fromHead / m_length));
        const QPointF a = m_points.at(std::max(0, i - 1)), b = m_points.at(std::min(n - 1, i + 1));
        const qreal length = std::max<qreal>(1e-3, distance(a, b));
        const float half = float(m_lineWidth) / 2 * share;
        const float nx = float(-(b.y() - a.y()) / length) * half, ny = float((b.x() - a.x()) / length) * half;
        // The material takes premultiplied colours.
        const float alpha = float(m_color.alphaF()) * share;
        const auto red = uchar(m_color.redF() * alpha * 255), green = uchar(m_color.greenF() * alpha * 255),
                   blue = uchar(m_color.blueF() * alpha * 255), opacity = uchar(alpha * 255);
        const float x = float(m_points.at(i).x()), y = float(m_points.at(i).y());
        v[2 * i].set(x + nx, y + ny, red, green, blue, opacity);
        v[2 * i + 1].set(x - nx, y - ny, red, green, blue, opacity);
    }
    node->markDirty(QSGNode::DirtyGeometry);
    return node;
}
